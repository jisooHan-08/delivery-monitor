param(
    [switch]$Apply
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$TfvarsPath = Join-Path $Root "terraform\terraform.tfvars"

if (-not (Test-Path $TfvarsPath)) {
    throw "terraform.tfvars not found."
}

function Get-Tfvar {
    param([string]$Name)

    $Content = Get-Content $TfvarsPath -Raw
    $Pattern = '(?m)^\s*' +
        [regex]::Escape($Name) +
        '\s*=\s*"([^"]+)"'

    $Match = [regex]::Match($Content, $Pattern)

    if (-not $Match.Success) {
        throw "Required variable not found: $Name"
    }

    return $Match.Groups[1].Value
}

$ApiUrl = Get-Tfvar "cloudstack_api_url"
$ApiKey = Get-Tfvar "cloudstack_api_key"
$SecretKey = Get-Tfvar "cloudstack_secret_key"

function Invoke-CloudStack {
    param(
        [string]$Command,
        [hashtable]$Parameters = @{}
    )

    $Query = @{
        command  = $Command
        apikey   = $ApiKey
        response = "json"
    }

    foreach ($Key in $Parameters.Keys) {
        $Query[$Key] = $Parameters[$Key]
    }

    $Pairs = foreach ($Key in ($Query.Keys | Sort-Object)) {
        "{0}={1}" -f $Key,
            [uri]::EscapeDataString([string]$Query[$Key])
    }

    $QueryString = $Pairs -join "&"
    $SigningString = $QueryString.ToLowerInvariant()

    $Hmac = New-Object System.Security.Cryptography.HMACSHA1

    try {
        $Hmac.Key = [Text.Encoding]::UTF8.GetBytes($SecretKey)

        $Signature = [Convert]::ToBase64String(
            $Hmac.ComputeHash(
                [Text.Encoding]::UTF8.GetBytes($SigningString)
            )
        )
    }
    finally {
        $Hmac.Dispose()
    }

    $EncodedSignature = [uri]::EscapeDataString($Signature)
    $Uri = "${ApiUrl}?${QueryString}&signature=${EncodedSignature}"

    try {
        Invoke-RestMethod -Uri $Uri -Method Get -TimeoutSec 60
    }
    catch {
        throw "CloudStack API request failed: $Command. Check API permissions and connectivity."
    }
}

$AllowedNames = @(
    "delivery-monitor-app1",
    "delivery-monitor-app2",
    "delivery-monitor-lb",
    "delivery-monitor-db",
    "delivery-monitor-cache",
    "delivery-monitor-monitor",
    "delivery-monitor-rebuild-test"
)

Write-Host "===== Destroyed VM Discovery ====="

$Response = Invoke-CloudStack "listVirtualMachines" @{
    state   = "Destroyed"
    listall = "false"
}

$Targets = @(
    $Response.listvirtualmachinesresponse.virtualmachine |
        Where-Object {
            $_.state -eq "Destroyed" -and
            $_.name -in $AllowedNames
        }
)

if ($Targets.Count -eq 0) {
    Write-Host "No matching destroyed VMs found."
    exit 0
}

$Targets |
    Select-Object name, state, id |
    Format-Table -AutoSize

Write-Host "Target count: $($Targets.Count)"

if (-not $Apply) {
    Write-Host "PREVIEW ONLY: No resources changed."
    exit 0
}

$Confirm = Read-Host "Type EXPUNGE to permanently remove these VMs"

if ($Confirm -cne "EXPUNGE") {
    Write-Host "Cancelled."
    exit 0
}

foreach ($VM in $Targets) {

    Write-Host "Expunging: $($VM.name)"

    $Result = Invoke-CloudStack "expungeVirtualMachine" @{
        id = $VM.id
    }

    $JobId = $Result.expungevirtualmachineresponse.jobid

    if (-not $JobId) {
        throw "No asynchronous job ID returned."
    }

    $Completed = $false

    for ($Attempt = 0; $Attempt -lt 60; $Attempt++) {

        Start-Sleep -Seconds 5

        $Job = Invoke-CloudStack "queryAsyncJobResult" @{
            jobid = $JobId
        }

        $Status = $Job.queryasyncjobresultresponse.jobstatus

        if ($Status -eq 1) {
            Write-Host "PASS: $($VM.name) expunged."
            $Completed = $true
            break
        }

        if ($Status -eq 2) {
            throw "Expunge failed: $($VM.name)"
        }
    }

    if (-not $Completed) {
        throw "Expunge timeout: $($VM.name)"
    }
}

Write-Host "===== Cleanup Completed ====="