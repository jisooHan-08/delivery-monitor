$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$TerraformDir = Join-Path $Root "terraform"
$PolicyDir = Join-Path $Root "policies"

$TempDir = Join-Path $env:LOCALAPPDATA `
    ("delivery-policy-" + [guid]::NewGuid().ToString())

$PlanFile = Join-Path $TempDir "policy.tfplan"
$JsonFile = Join-Path $TempDir "policy.json"

$Result = 1
$LocationChanged = $false

try {
    Write-Host "========================================"
    Write-Host "Delivery Monitor - Policy as Code"
    Write-Host "========================================"

    New-Item -ItemType Directory `
        -Path $TempDir -Force | Out-Null

    Push-Location $TerraformDir
    $LocationChanged = $true

    Write-Host "`n===== Terraform Plan ====="

    & terraform plan `
        -input=false `
        -no-color `
        "-out=$PlanFile"

    if ($LASTEXITCODE -ne 0) {
        throw "Terraform plan failed"
    }

    Write-Host "`n===== Convert Plan to JSON ====="

    $PlanJson = & terraform show -json $PlanFile

    if ($LASTEXITCODE -ne 0) {
        throw "Terraform JSON conversion failed"
    }

    [System.IO.File]::WriteAllText(
        $JsonFile,
        ($PlanJson -join "`n"),
        [System.Text.UTF8Encoding]::new($false)
    )

    Write-Host "Plan JSON generated"

    Write-Host "`n===== Rego Validation ====="

    & opa check --strict $PolicyDir

    if ($LASTEXITCODE -ne 0) {
        throw "Rego validation failed"
    }

    Write-Host "Rego validation: PASS"

    Write-Host "`n===== Managed VM Count ====="

    & opa eval `
        --data $PolicyDir `
        --input $JsonFile `
        --format pretty `
        'count(data.terraform.vm_resources)'

    if ($LASTEXITCODE -ne 0) {
        throw "VM count evaluation failed"
    }

    Write-Host "`n===== Policy Violations ====="

    & opa eval `
        --data $PolicyDir `
        --input $JsonFile `
        --format pretty `
        'data.terraform.deny'

    if ($LASTEXITCODE -ne 0) {
        throw "Policy evaluation failed"
    }

    Write-Host "`n===== Final Policy Decision ====="

    & opa eval `
        --data $PolicyDir `
        --input $JsonFile `
        --format pretty `
        --fail `
        'data.terraform.allow == true'

    if ($LASTEXITCODE -ne 0) {
        throw "Infrastructure policy violation detected"
    }

    Write-Host "`nALL INFRASTRUCTURE POLICIES PASSED" `
        -ForegroundColor Green

    $Result = 0
}
catch {
    Write-Host "`nPOLICY CHECK FAILED" `
        -ForegroundColor Red

    Write-Host $_.Exception.Message
}
finally {
    if ($LocationChanged) {
        Pop-Location
    }

    if (Test-Path $TempDir) {
        Remove-Item $TempDir -Recurse -Force
    }

    Write-Host "`nTemporary plan files removed."
}

exit $Result