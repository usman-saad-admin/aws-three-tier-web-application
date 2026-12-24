<#
.SYNOPSIS
    Offline validation script for CloudTrack Terraform IaC and FastAPI tests (zero AWS charges).
#>
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
Write-Host "=== CloudTrack Local Offline Validation ===" -ForegroundColor Cyan

# 1. Terraform formatting & validation
if (Get-Command terraform -ErrorAction SilentlyContinue) {
    Write-Host "`n[1/3] Checking Terraform version & formatting..." -ForegroundColor Yellow
    terraform version
    terraform fmt -check -recursive -diff "$RepoRoot\terraform"

    $Dirs = @(
        "terraform\bootstrap",
        "terraform\modules\networking",
        "terraform\modules\security",
        "terraform\modules\alb",
        "terraform\modules\compute",
        "terraform\modules\rds",
        "terraform\modules\storage-cdn",
        "terraform\modules\monitoring",
        "terraform\environments\dev",
        "terraform\environments\prod"
    )

    Write-Host "`n[2/3] Running terraform init -backend=false & validate across all stacks..." -ForegroundColor Yellow
    foreach ($Dir in $Dirs) {
        $FullPath = Join-Path $RepoRoot $Dir
        Write-Host " -> Validating $Dir"
        Push-Location $FullPath
        try {
            terraform init -backend=false -input=false | Out-Null
            terraform validate
        } finally {
            Pop-Location
        }
    }
} else {
    Write-Warning "Terraform CLI not installed on PATH. Install Terraform >= 1.10 to run IaC validation."
}

# 2. FastAPI pytest suite
Write-Host "`n[3/3] Checking Python & running FastAPI pytest suite..." -ForegroundColor Yellow
if (Get-Command pytest -ErrorAction SilentlyContinue) {
    Push-Location "$RepoRoot\application\backend"
    try {
        pytest -v
    } finally {
        Pop-Location
    }
} else {
    Write-Warning "pytest not found on PATH. Create a venv in application\backend and install requirements.txt to run tests."
}

Write-Host "`nValidation script finished." -ForegroundColor Green
