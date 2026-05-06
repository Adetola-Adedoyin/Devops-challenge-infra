param(
    [string]$BucketName = "devops-challenge-tfstate",
    [string]$Region = "us-east-1"
)

$ErrorActionPreference = "Stop"

Write-Host "Creating S3 state bucket: $BucketName in $Region..." -ForegroundColor Cyan

try {
    aws s3api head-bucket --bucket $BucketName 2>$null
    Write-Host "Bucket $BucketName already exists, skipping creation." -ForegroundColor Yellow
} catch {
    Write-Host "Creating bucket..." -ForegroundColor Green
    
    if ($Region -eq "us-east-1") {
        aws s3api create-bucket --bucket $BucketName --region $Region
    } else {
        aws s3api create-bucket --bucket $BucketName --region $Region --create-bucket-configuration LocationConstraint=$Region
    }

    Write-Host "Enabling versioning..." -ForegroundColor Green
    aws s3api put-bucket-versioning --bucket $BucketName --versioning-configuration Status=Enabled

    Write-Host "Enabling encryption..." -ForegroundColor Green
    aws s3api put-bucket-encryption --bucket $BucketName --server-side-encryption-configuration '{\"Rules\":[{\"ApplyServerSideEncryptionByDefault\":{\"SSEAlgorithm\":\"AES256\"}}]}'

    Write-Host "Blocking public access..." -ForegroundColor Green
    aws s3api put-public-access-block --bucket $BucketName --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

    Write-Host "Bucket $BucketName created and configured." -ForegroundColor Green
}

Write-Host ""
Write-Host "Run the following to initialise Terraform:" -ForegroundColor Cyan
Write-Host "  terraform init -backend-config=`"bucket=$BucketName`" -backend-config=`"region=$Region`"" -ForegroundColor White
