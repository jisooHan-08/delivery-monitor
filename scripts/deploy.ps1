
param(
    [string]$SshKey = "$HOME\.ssh\delivery-monitor-deploy",
    [switch]$Apply,
    [string]$BackupFile
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$TerraformDir = Join-Path $Root "terraform"
$ProvisionDir = Join-Path $PSScriptRoot "provision"
$ConfigDir = Join-Path $Root "config"
$AppDir = Join-Path $Root "app"

$Roles = @(
    "db", "cache", "app1", "app2", "lb", "monitor"
)

$SshOptions = @(
    "-i", $SshKey,
    "-o", "IdentitiesOnly=yes",
    "-o", "BatchMode=yes",
    "-o", "ConnectTimeout=10",
    "-o", "ServerAliveInterval=5",
    "-o", "ServerAliveCountMax=2",
    "-o", "StrictHostKeyChecking=yes"
)

function Assert-ExitCode {
    param([string]$Message)

    if ($LASTEXITCODE -ne 0) {
        throw "$Message (exit code: $LASTEXITCODE)"
    }
}

function New-DeploymentPassword {
    $bytes = New-Object byte[] 32
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()

    try {
        $rng.GetBytes($bytes)
        return ([BitConverter]::ToString($bytes)).Replace("-", "").ToLower()
    }
    finally {
        $rng.Dispose()
    }
}

function Write-LinuxFile {
    param(
        [string]$Path,
        [string]$Content
    )

    $Content = $Content.Replace("`r`n", "`n")

    [System.IO.File]::WriteAllText(
        $Path,
        $Content,
        [System.Text.UTF8Encoding]::new($false)
    )
}

function Invoke-Remote {
    param(
        [string]$Role,
        [string]$Command,
        [int]$TimeoutSeconds = 1800
    )

    $target = "ubuntu@$($IPs[$Role])"

    Write-Host "[SSH START] $Role" -ForegroundColor Cyan

    $arguments = @("-n", "-T") + $SshOptions + @(
        $target,
        $Command
    )

    $job = Start-Job -ScriptBlock {
        param($sshArgs)

        $ErrorActionPreference = "Continue"

        & ssh.exe @sshArgs 2>&1 | ForEach-Object {
            $_.ToString()
        }

        $exitCode = $LASTEXITCODE

        if ($exitCode -ne 0) {
            throw "SSH exit code: $exitCode"
        }

    } -ArgumentList (,$arguments)

    try {
        $timer = [System.Diagnostics.Stopwatch]::StartNew()

        while ($job.State -in @("NotStarted", "Running")) {

            Receive-Job -Job $job -ErrorAction Continue

            if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
                throw "SSH timeout: $Role ($TimeoutSeconds seconds)"
            }

            Start-Sleep -Milliseconds 500
        }

        Receive-Job -Job $job -ErrorAction Continue

        if ($job.State -ne "Completed") {
            throw "Remote command failed: $Role"
        }

        Write-Host "[SSH PASS] $Role" -ForegroundColor Green
    }
    finally {
        if ($job.State -in @("NotStarted", "Running")) {
            Stop-Job -Job $job
        }

        Remove-Job -Job $job -Force
    }
}

function Copy-Remote {
    param(
        [string]$Role,
        [string]$Source,
        [string]$Destination
    )

    $target = "ubuntu@$($IPs[$Role]):$Destination"

    & scp @SshOptions -r $Source $target

    Assert-ExitCode "File transfer failed: $Role"
}

function Write-RenderedConfig {
    param(
        [string]$Source,
        [string]$Destination,
        [hashtable]$Values
    )

    $content = [System.IO.File]::ReadAllText($Source)

    foreach ($key in $Values.Keys) {
        $content = $content.Replace(
            "{{$key}}",
            [string]$Values[$key]
        )
    }

    if ($content -match '\{\{[^}]+\}\}') {
        throw "Unresolved configuration placeholder: $Source"
    }

    Write-LinuxFile $Destination $content
}

function Write-NetworkConfig {
    param(
        [string]$Source,
        [string]$Destination
    )

    $content = [System.IO.File]::ReadAllText($Source)

    $oldAddresses = @{
        "10.0.11.27" = "app1"
        "10.0.11.26" = "app2"
        "10.0.11.28" = "db"
        "10.0.11.29" = "cache"
        "10.0.11.18" = "lb"
        "10.0.11.6"  = "monitor"
    }

    $pattern = '(?<![\d.])(?:' + (
        ($oldAddresses.Keys | ForEach-Object {
            [regex]::Escape($_)
        }) -join '|'
    ) + ')(?![\d.])'

    $content = [regex]::Replace(
        $content,
        $pattern,
        {
            param($match)
            return [string]$IPs[$oldAddresses[$match.Value]]
        }
    )

    Write-LinuxFile $Destination $content
}

Write-Host "========================================"
Write-Host "Delivery Monitor - Deployment"
Write-Host "========================================"

# Read Terraform output
Push-Location $TerraformDir

try {
    $output = & terraform output -json instance_ips
    Assert-ExitCode "Terraform output failed"

    $parsed = ($output -join "`n") | ConvertFrom-Json
}
finally {
    Pop-Location
}

$IPs = @{}

foreach ($role in $Roles) {
    $value = $parsed.$role

    if (-not $value) {
        throw "Missing Terraform output: $role"
    }

    $address = [System.Net.IPAddress]::Parse($value)

    if ($address.AddressFamily -ne
        [System.Net.Sockets.AddressFamily]::InterNetwork) {
        throw "Invalid IPv4 address: $role"
    }

    $IPs[$role] = $address.ToString()
}

if (@($IPs.Values | Sort-Object -Unique).Count -ne 6) {
    throw "Duplicate server IP addresses"
}

# Verify required local files
$requiredFiles = @(
    "scripts\provision\setup-common.sh",
    "scripts\provision\setup-db.sh",
    "scripts\provision\setup-redis.sh",
    "scripts\provision\setup-app.sh",
    "scripts\provision\setup-lb.sh",
    "scripts\provision\setup-monitor.sh",
    "config\postgresql\delivery-monitor.conf",
    "config\postgresql\pg_hba.conf",
    "config\redis\delivery-monitor.conf",
    "config\gunicorn\delivery-monitor.service",
    "config\nginx\nginx.conf",
    "config\nginx\delivery-monitor.conf",
    "config\prometheus\prometheus.yml",
    "app\.env.example",
    "app\app.py",
    "app\database.py",
    "app\detector.py",
    "app\requirements.txt",
    "app\init.sql",
    "app\seed.py",
    "app\static\style.css",
    "app\static\dashboard.js",
    "app\templates\index.html"
)

foreach ($file in $requiredFiles) {
    if (-not (Test-Path (Join-Path $Root $file))) {
        throw "Missing required file: $file"
    }
}

if (-not (Test-Path $SshKey)) {
    throw "SSH private key not found"
}

# Validate backup path when supplied
if ($BackupFile) {
    $BackupFile = (Resolve-Path $BackupFile).Path

    if (-not (Test-Path $BackupFile -PathType Leaf)) {
        throw "Database backup file not found"
    }
}

# Check SSH and sudo access
Write-Host "`n===== Deployment Preflight ====="

foreach ($role in $Roles) {
    Write-Host "Checking $role ..."

    Invoke-Remote $role `
        "hostname; sudo -n true && echo AUTOMATION_READY"
}

# Default execution is read-only
if (-not $Apply) {
    Write-Host "`nPreflight completed successfully."
    Write-Host "No deployment changes were made."
    Write-Host "Use -Apply only for newly provisioned servers."
    return
}

# Prevent accidental deployment
Write-Host "`nWARNING: This deployment changes server configuration"
Write-Host "and database/cache credentials."
Write-Host "Use only newly provisioned servers."

$confirmation = Read-Host "Type DEPLOY-NEW to continue"

if ($confirmation -cne "DEPLOY-NEW") {
    throw "Deployment cancelled"
}

# Refuse deployment over existing application or database

Write-Host "`n===== Fresh Server Safety Checks ====="

foreach ($role in @("app1", "app2")) {

    Write-Host "Checking fresh application server: $role"

    Invoke-Remote $role `
        "test ! -e /home/ubuntu/delivery-monitor/.env && test ! -e /etc/systemd/system/delivery-monitor.service && echo FRESH_SERVER_OK" `
        -TimeoutSeconds 30
}

Write-Host "Checking fresh database server"

Invoke-Remote "db" `
    "test ! -d /etc/postgresql/16/main && echo FRESH_SERVER_OK" `
    -TimeoutSeconds 30

Write-Host "Checking fresh cache server"

Invoke-Remote "cache" `
    "test ! -e /etc/redis/redis.conf && echo FRESH_SERVER_OK" `
    -TimeoutSeconds 30

Write-Host "Checking fresh load balancer"

Invoke-Remote "lb" `
    "test ! -e /etc/nginx/sites-available/delivery-monitor && echo FRESH_SERVER_OK" `
    -TimeoutSeconds 30

Write-Host "Checking fresh monitoring server"

Invoke-Remote "monitor" `
    "test ! -e /etc/prometheus/prometheus.yml && echo FRESH_SERVER_OK" `
    -TimeoutSeconds 30

Write-Host "All fresh server checks passed." -ForegroundColor Green

# Create temporary deployment directory
$DeploymentId = [guid]::NewGuid().ToString("N")
$Stage = Join-Path $env:LOCALAPPDATA "delivery-deploy-$DeploymentId"
$RemoteStage = "/home/ubuntu/.delivery-deploy-$DeploymentId"

$DBPassword = $null
$RedisPassword = $null
$CreatedRemote = @()

try {
    New-Item -ItemType Directory -Path $Stage | Out-Null

    # Restrict local staging directory permissions
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name

    & icacls $Stage /inheritance:r /grant:r "${identity}:(OI)(CI)F" | Out-Null
    Assert-ExitCode "Failed to secure deployment directory"

    $DBPassword = New-DeploymentPassword
    $RedisPassword = New-DeploymentPassword

    foreach ($role in $Roles) {
        $roleDir = Join-Path $Stage $role

        New-Item -ItemType Directory -Path $roleDir | Out-Null

        Copy-Item `
            (Join-Path $ProvisionDir "setup-common.sh") `
            $roleDir
    }

    # PostgreSQL configuration
    $dbDir = Join-Path $Stage "db"

    Copy-Item (Join-Path $ProvisionDir "setup-db.sh") $dbDir
    Copy-Item (Join-Path $AppDir "init.sql") $dbDir

    Write-RenderedConfig `
        (Join-Path $ConfigDir "postgresql\delivery-monitor.conf") `
        (Join-Path $dbDir "delivery-monitor.conf") `
        @{ DB_IP = $IPs["db"] }

    Write-RenderedConfig `
        (Join-Path $ConfigDir "postgresql\pg_hba.conf") `
        (Join-Path $dbDir "pg_hba.conf") `
        @{
            APP1_IP = $IPs["app1"]
            APP2_IP = $IPs["app2"]
        }

    Write-LinuxFile `
        (Join-Path $dbDir "db_password") `
        $DBPassword

    if ($BackupFile) {
        Copy-Item $BackupFile (Join-Path $dbDir "restore.dump")
    }

    # Redis configuration
    $cacheDir = Join-Path $Stage "cache"

    Copy-Item (Join-Path $ProvisionDir "setup-redis.sh") $cacheDir

    Write-RenderedConfig `
        (Join-Path $ConfigDir "redis\delivery-monitor.conf") `
        (Join-Path $cacheDir "delivery-monitor.conf") `
        @{
            CACHE_IP = $IPs["cache"]
            REDIS_PASSWORD = $RedisPassword
        }

    # Application configuration
    foreach ($role in @("app1", "app2")) {
        $roleDir = Join-Path $Stage $role
        $sourceDir = Join-Path $roleDir "app"

        New-Item -ItemType Directory -Path $sourceDir | Out-Null

        Copy-Item (Join-Path $ProvisionDir "setup-app.sh") $roleDir

        Copy-Item `
            (Join-Path $ConfigDir "gunicorn\delivery-monitor.service") `
            $roleDir

        foreach ($file in @(
            "app.py",
            "database.py",
            "detector.py",
            "requirements.txt",
            "init.sql",
            "seed.py"
        )) {
            Copy-Item (Join-Path $AppDir $file) $sourceDir
        }

        Copy-Item (Join-Path $AppDir "static") $sourceDir -Recurse
        Copy-Item (Join-Path $AppDir "templates") $sourceDir -Recurse

        Write-RenderedConfig `
            (Join-Path $AppDir ".env.example") `
            (Join-Path $sourceDir ".env") `
            @{
                DB_IP = $IPs["db"]
                CACHE_IP = $IPs["cache"]
                DB_PASSWORD = $DBPassword
                REDIS_PASSWORD = $RedisPassword
                APP_SERVER_NAME = $role
            }
    }

    # Nginx configuration
    $lbDir = Join-Path $Stage "lb"

    Copy-Item (Join-Path $ProvisionDir "setup-lb.sh") $lbDir
    Copy-Item (Join-Path $ConfigDir "nginx\nginx.conf") $lbDir

    Write-NetworkConfig `
        (Join-Path $ConfigDir "nginx\delivery-monitor.conf") `
        (Join-Path $lbDir "delivery-monitor.conf")

    # Prometheus configuration
    $monitorDir = Join-Path $Stage "monitor"

    Copy-Item (Join-Path $ProvisionDir "setup-monitor.sh") $monitorDir

    Write-NetworkConfig `
        (Join-Path $ConfigDir "prometheus\prometheus.yml") `
        (Join-Path $monitorDir "prometheus.yml")

    # Upload deployment files
    foreach ($role in $Roles) {
        Write-Host "`n===== Uploading: $role ====="

        Invoke-Remote $role `
            "umask 077; mkdir -m 700 $RemoteStage"

        $CreatedRemote += $role

        Copy-Remote `
            $role `
            (Join-Path $Stage $role) `
            $RemoteStage

        Invoke-Remote $role `
            "chmod -R go-rwx $RemoteStage; find $RemoteStage -name '*.sh' -exec bash -n {} \;"
    }

    # Common packages on all servers
    foreach ($role in $Roles) {
        Write-Host "`n===== Common setup: $role ====="

        Invoke-Remote $role `
            "bash $RemoteStage/$role/setup-common.sh"
    }

    # PostgreSQL
    Write-Host "`n===== PostgreSQL setup ====="

    Invoke-Remote "db" `
        "bash $RemoteStage/db/setup-db.sh"

    # Restore only into the newly initialized database
    if ($BackupFile) {
        Write-Host "`n===== Database restore ====="

        Invoke-Remote "db" `
            "sudo -u postgres psql -d delivery_monitor -Atc 'SELECT COUNT(*) FROM shipments'"

        Invoke-Remote "db" `
            "sudo cat $RemoteStage/db/restore.dump | sudo -u postgres pg_restore --clean --if-exists --exit-on-error --single-transaction -d delivery_monitor"

        Invoke-Remote "db" `
            "sudo -u postgres psql -d delivery_monitor -c 'SELECT COUNT(*) FROM shipments; SELECT COUNT(*) FROM shipment_events;'"
    }

    # Redis
    Write-Host "`n===== Redis setup ====="

    Invoke-Remote "cache" `
        "bash $RemoteStage/cache/setup-redis.sh"

    # Application servers
    foreach ($role in @("app1", "app2")) {
        Write-Host "`n===== Application setup: $role ====="

        Invoke-Remote $role `
            "bash $RemoteStage/$role/setup-app.sh"
    }

    # Load balancer
    Write-Host "`n===== Load balancer setup ====="

    Invoke-Remote "lb" `
        "bash $RemoteStage/lb/setup-lb.sh"

    # Monitoring
    Write-Host "`n===== Monitoring setup ====="

    Invoke-Remote "monitor" `
        "bash $RemoteStage/monitor/setup-monitor.sh"

    Write-Host "`n========================================"
    Write-Host "Deployment completed"
    Write-Host "Run verify.ps1 for final validation."
    Write-Host "========================================"
}
finally {
    # Remove temporary remote files
    foreach ($role in $CreatedRemote) {
        try {
            Invoke-Remote $role "rm -rf -- $RemoteStage"
        }
        catch {
            Write-Warning "Remote cleanup required: $role $RemoteStage"
        }
    }

    # Remove temporary local files
    if (Test-Path $Stage) {
        Remove-Item $Stage -Recurse -Force
    }

    $DBPassword = $null
    $RedisPassword = $null
}
