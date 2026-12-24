<#
.SYNOPSIS
    Deploys CloudTrack backend (via private S3 + SSM Run Command, zero SSH) and frontend (S3 + CloudFront invalidation).
.PARAMETER Environment
    Target environment ('dev' or 'prod'). Must already be provisioned via Terraform.
#>
param(
    [Parameter(Mandatory = $false)]
    [ValidateSet("dev", "prod")]
    [string]$Environment = "dev",

    [Parameter(Mandatory = $false)]
    [string]$AwsRegion = "us-east-1"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$EnvDir   = Join-Path $RepoRoot "terraform\environments\$Environment"

Write-Host "=== Deploying CloudTrack Application to '$Environment' ($AwsRegion) ===" -ForegroundColor Cyan

Push-Location $EnvDir
try {
    $StaticBucket    = terraform output -raw static_bucket_name
    $ArtifactsBucket = terraform output -raw app_artifacts_bucket_name
    $CfDistId        = terraform output -raw cloudfront_distribution_id
    $AppUrl          = terraform output -raw application_url
} finally {
    Pop-Location
}

# 1. Package backend (excluding tests & virtualenvs) and upload to private artifacts bucket
$ArchivePath = Join-Path $env:TEMP "cloudtrack-backend.tar.gz"
if (Test-Path $ArchivePath) { Remove-Item $ArchivePath -Force }

Write-Host "[1/4] Packaging FastAPI backend..." -ForegroundColor Yellow
tar -czf $ArchivePath -C "$RepoRoot\application\backend" Dockerfile requirements.txt app

Write-Host "[2/4] Uploading backend bundle to private S3 bucket ($ArtifactsBucket)..." -ForegroundColor Yellow
aws s3 cp $ArchivePath "s3://$ArtifactsBucket/artifacts/cloudtrack-backend.tar.gz" --region $AwsRegion

# 2. Trigger keyless deployment on private EC2 instances via SSM Run Command (zero SSH)
Write-Host "[3/4] Triggering rolling container rebuild via AWS SSM Run Command..." -ForegroundColor Yellow
aws ssm send-command `
    --region $AwsRegion `
    --document-name "AWS-RunShellScript" `
    --targets "Key=tag:Project,Values=cloudtrack" "Key=tag:Environment,Values=$Environment" `
    --parameters 'commands=["/usr/local/bin/cloudtrack-deploy.sh"]' `
    --comment "CloudTrack automated container deployment ($Environment)"

# 3. Sync static frontend to private S3 static bucket & invalidate CloudFront cache
Write-Host "[4/4] Syncing static frontend to S3 ($StaticBucket) and invalidating CloudFront ($CfDistId)..." -ForegroundColor Yellow
aws s3 sync "$RepoRoot\application\frontend" "s3://$StaticBucket" --delete --region $AwsRegion
aws cloudfront create-invalidation --distribution-id $CfDistId --paths "/*"

Write-Host "`nDeployment triggered! Verify health at: $AppUrl/api/health and $AppUrl/api/health/db" -ForegroundColor Green
