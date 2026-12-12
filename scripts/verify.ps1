
param(
    [string]$SshKey = "$HOME\.ssh\delivery-monitor-deploy"
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$TerraformDir = Join-Path $Root "terraform"

$Roles = @(
    "app1", "app2", "db", "cache", "lb", "monitor"
)

$SshOptions = @(
    "-i", $SshKey,
    "-o", "IdentitiesOnly=yes",
    "-o", "BatchMode=yes",
    "-o", "ConnectTimeout=10",
    "-o", "StrictHostKeyChecking=yes"
)

$Results = New-Object System.Collections.ArrayList

function Test-Check {
    param(
        [string]$Name,
        [scriptblock]$Action
    )

    try {
        & $Action

        Write-Host "[PASS] $Name" -ForegroundColor Green

        [void]$Results.Add(
            [pscustomobject]@{
                Check = $Name
                Result = "PASS"
            }
        )
    }
    catch {
        Write-Host "[FAIL] $Name" -ForegroundColor Red
        Write-Host $_.Exception.Message

        [void]$Results.Add(
            [pscustomobject]@{
                Check = $Name
                Result = "FAIL"
            }
        )
    }
}

function Invoke-Remote {
    param(
        [string]$Role,
        [string]$Command
    )

    $target = "ubuntu@$($IPs[$Role])"

    $output = & ssh @SshOptions $target $Command

    if ($LASTEXITCODE -ne 0) {
        throw "Remote command failed: $Role"
    }

    return $output
}

function Test-Service {
    param(
        [string]$Role,
        [string]$Service
    )

    Invoke-Remote $Role `
        "systemctl is-active --quiet $Service && systemctl is-enabled --quiet $Service" |
        Out-Null
}

function Get-Json {
    param([string]$Url)

    return Invoke-RestMethod `
        -Uri $Url `
        -Method Get `
        -TimeoutSec 10
}

function Assert-Health {
    param($Health)

    if ($Health.status -ne "healthy") {
        throw "Application is not healthy"
    }

    if ($Health.database -ne "up") {
        throw "Database connection is down"
    }

    if ($Health.redis -ne "up") {
        throw "Redis connection is down"
    }

    if ($Health.cache_enabled -ne $true) {
        throw "Application cache is disabled"
    }
}

Write-Host "========================================"
Write-Host "Delivery Monitor - Integration Verification"
Write-Host "========================================"

# Read Terraform output
Push-Location $TerraformDir

try {
    $output = & terraform output -json instance_ips

    if ($LASTEXITCODE -ne 0) {
        throw "Terraform output failed"
    }

    $parsed = ($output -join "`n") | ConvertFrom-Json
}
finally {
    Pop-Location
}

$IPs = @{}

foreach ($role in $Roles) {
    if (-not $parsed.$role) {
        throw "Missing Terraform output: $role"
    }

    $IPs[$role] = [string]$parsed.$role
}

# SSH connectivity
Write-Host "`n===== SSH Connectivity ====="

foreach ($role in $Roles) {
    Test-Check "$role SSH and sudo" {
        Invoke-Remote $role "sudo -n true" | Out-Null
    }
}

# Service verification
Write-Host "`n===== System Services ====="

$Services = [ordered]@{
    app1    = "delivery-monitor"
    app2    = "delivery-monitor"
    db      = "postgresql"
    cache   = "redis-server"
    lb      = "nginx"
    monitor = "prometheus"
}

foreach ($role in $Roles) {
    Test-Check "$role service active and enabled" {
        Test-Service $role $Services[$role]
    }
}

# Node Exporter
Write-Host "`n===== Node Exporter ====="

foreach ($role in $Roles) {
    Test-Check "$role node exporter" {
        Test-Service $role "prometheus-node-exporter"

        Invoke-Remote $role `
            "curl -fsS --max-time 5 http://127.0.0.1:9100/metrics -o /dev/null" |
            Out-Null
    }
}

# PostgreSQL
Write-Host "`n===== PostgreSQL Verification ====="

Test-Check "PostgreSQL readiness" {
    Invoke-Remote "db" `
        "pg_isready -h 127.0.0.1 -p 5432" |
        Out-Null
}

Test-Check "PostgreSQL tables and record counts" {
    $shipments = Invoke-Remote "db" `
        "sudo -n -u postgres psql -d delivery_monitor -Atc 'SELECT COUNT(*) FROM shipments'"

    $events = Invoke-Remote "db" `
        "sudo -n -u postgres psql -d delivery_monitor -Atc 'SELECT COUNT(*) FROM shipment_events'"

    Write-Host "Shipments: $shipments"
    Write-Host "Shipment events: $events"

    if ([long]$shipments -lt 0 -or [long]$events -lt 0) {
        throw "Invalid database record counts"
    }
}

# Redis
Write-Host "`n===== Redis Verification ====="

Test-Check "Redis authentication required" {
    $response = Invoke-Remote "cache" `
        "env -u REDISCLI_AUTH redis-cli -h 127.0.0.1 -p 6379 PING"

    if (($response -join "`n") -notmatch "NOAUTH") {
        throw "Redis authentication requirement not confirmed"
    }
}

# Application health
Write-Host "`n===== Application Health ====="

foreach ($role in @("app1", "app2")) {
    Test-Check "$role database and Redis connectivity" {
        $url = "http://$($IPs[$role]):8000/health"
        $health = Get-Json $url

        Assert-Health $health

        if ($health.server -ne $role) {
            throw "Unexpected application server name"
        }

        Write-Host "Status: $($health.status)"
        Write-Host "Database: $($health.database)"
        Write-Host "Redis: $($health.redis)"
        Write-Host "Cache enabled: $($health.cache_enabled)"
    }

    Test-Check "$role metrics endpoint" {
        Invoke-Remote $role `
            "curl -fsS --max-time 5 http://127.0.0.1:8000/metrics -o /dev/null" |
            Out-Null
    }
}

# Nginx
Write-Host "`n===== Load Balancer Verification ====="

Test-Check "Nginx configuration" {
    Invoke-Remote "lb" "sudo -n nginx -t 2>&1"
}

Test-Check "Load balancer health" {
    $health = Get-Json "http://$($IPs['lb'])/health"

    Assert-Health $health
}

Test-Check "Load balancer distribution" {
    $counts = @{
        app1 = 0
        app2 = 0
    }

    for ($i = 0; $i -lt 20; $i++) {
        $response = Get-Json `
            "http://$($IPs['lb'])/api/summary"

        if (-not $counts.ContainsKey([string]$response.server)) {
            throw "Unexpected backend server"
        }

        if ($null -eq $response.summary) {
            throw "Missing summary response"
        }

        $counts[$response.server]++
    }

    Write-Host "App1 requests: $($counts['app1'])"
    Write-Host "App2 requests: $($counts['app2'])"

    if ($counts["app1"] -eq 0 -or $counts["app2"] -eq 0) {
        throw "Traffic was not distributed to both servers"
    }
}

# Compare application results
Write-Host "`n===== Application Consistency ====="

Test-Check "App1 and App2 summary consistency" {
    $app1 = Get-Json `
        "http://$($IPs['app1']):8000/api/summary"

    $app2 = Get-Json `
        "http://$($IPs['app2']):8000/api/summary"

    if ($null -eq $app1.summary -or $null -eq $app2.summary) {
        throw "Missing summary data"
    }

    $summary1 = $app1.summary |
        ConvertTo-Json -Depth 20 -Compress

    $summary2 = $app2.summary |
        ConvertTo-Json -Depth 20 -Compress

    if ($summary1 -ne $summary2) {
        throw "Application summary responses differ"
    }

    Write-Host $summary1
}

# Prometheus
Write-Host "`n===== Prometheus Verification ====="

Test-Check "Prometheus readiness" {
    Invoke-Remote "monitor" `
        "curl -fsS --max-time 5 http://127.0.0.1:9090/-/ready -o /dev/null" |
        Out-Null
}

Test-Check "Prometheus monitoring targets" {
    $response = Get-Json `
        "http://$($IPs['monitor']):9090/api/v1/targets"

    if ($response.status -ne "success") {
        throw "Prometheus target API failed"
    }

    $targets = $response.data.activeTargets

    $expected = @{
        "delivery-monitor-app" = 2
        "delivery-monitor-node" = 6
    }

    foreach ($job in $expected.Keys) {
        $matched = @(
            $targets | Where-Object {
                $_.labels.job -eq $job
            }
        )

        $healthy = @(
            $matched | Where-Object {
                $_.health -eq "up"
            }
        )

        Write-Host "$job : $($healthy.Count)/$($expected[$job]) UP"

        if ($matched.Count -ne $expected[$job] -or
            $healthy.Count -ne $expected[$job]) {

            throw "Unhealthy monitoring targets: $job"
        }
    }
}

# Final report
Write-Host "`n========================================"
Write-Host "Verification Summary"
Write-Host "========================================"

$Results | Format-Table -AutoSize

$passed = @(
    $Results | Where-Object {
        $_.Result -eq "PASS"
    }
).Count

$failed = @(
    $Results | Where-Object {
        $_.Result -eq "FAIL"
    }
).Count

$total = $Results.Count

Write-Host "Total checks : $total"
Write-Host "Passed       : $passed"
Write-Host "Failed       : $failed"

if ($failed -gt 0) {
    Write-Host "VERIFICATION FAILED" -ForegroundColor Red
    exit 1
}

Write-Host "ALL VERIFICATION CHECKS PASSED" -ForegroundColor Green

exit 0
