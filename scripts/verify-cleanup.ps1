<#
.SYNOPSIS
    Post-destroy AWS billing safety audit: verifies ZERO chargeable CloudTrack resources remain in us-east-1.
#>
param(
    [string]$AwsRegion = "us-east-1"
)

Write-Host "=== CloudTrack Post-Destroy AWS Cost Safety Audit ($AwsRegion) ===" -ForegroundColor Cyan

Write-Host "`n1. Active NAT Gateways (Expected: []):" -ForegroundColor Yellow
aws ec2 describe-nat-gateways --region $AwsRegion --filter "Name=state,Values=available,pending" --query "NatGateways[*].NatGatewayId"

Write-Host "`n2. Allocated Elastic IPs (Expected: []):" -ForegroundColor Yellow
aws ec2 describe-addresses --region $AwsRegion --query "Addresses[*].[AllocationId,PublicIp,AssociationId]"

Write-Host "`n3. CloudTrack EC2 Instances (Expected: []):" -ForegroundColor Yellow
aws ec2 describe-instances --region $AwsRegion --filters "Name=tag:Project,Values=cloudtrack" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[*].Instances[*].[InstanceId,State.Name]"

Write-Host "`n4. CloudTrack EBS Volumes (Expected: []):" -ForegroundColor Yellow
aws ec2 describe-volumes --region $AwsRegion --filters "Name=tag:Project,Values=cloudtrack" --query "Volumes[*].[VolumeId,State,Size]"

Write-Host "`n5. CloudTrack Application Load Balancers (Expected: []):" -ForegroundColor Yellow
aws elbv2 describe-load-balancers --region $AwsRegion --query "LoadBalancers[?contains(LoadBalancerName, 'cloudtrack')].LoadBalancerArn"

Write-Host "`n6. CloudTrack RDS Instances (Expected: []):" -ForegroundColor Yellow
aws rds describe-db-instances --region $AwsRegion --query "DBInstances[?contains(DBInstanceIdentifier, 'cloudtrack')].[DBInstanceIdentifier,DBInstanceStatus]"

Write-Host "`n7. CloudTrack CloudFront Distributions (Expected: []):" -ForegroundColor Yellow
aws cloudfront list-distributions --query "DistributionList.Items[?contains(Comment, 'CloudTrack')].[Id,Status,Enabled]"

Write-Host "`n8. CloudTrack Secrets Manager Secrets (Expected: []):" -ForegroundColor Yellow
aws secretsmanager list-secrets --region $AwsRegion --query "SecretList[?contains(Name, 'cloudtrack') || contains(Name, 'rds!db')].[Name,DeletedDate]"

Write-Host "`nAudit complete. Confirm every section above returned empty [] before closing your session." -ForegroundColor Green
