<#
.SYNOPSIS
    Checks the state storage and proves the code and Azure agree.

.DESCRIPTION
    1. Confirms the state account has shared keys off, versioning on and a delete lock,
       and that the state blob exists.
    2. Runs terraform plan -detailed-exitcode. Exit code 0 means Azure matches the code.
    3. With -SimulateDrift, first adds a tag to the resource group outside Terraform, so
       the plan shows what drift looks like.

.PARAMETER Prefix
    Prefix used by bootstrap-state.ps1.

.PARAMETER SimulateDrift
    Change the resource group outside Terraform before planning.

.EXAMPLE
    ./test.ps1 -Prefix lab13

.EXAMPLE
    ./test.ps1 -Prefix lab13 -SimulateDrift

.NOTES
    Author: Darius James
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [switch] $SimulateDrift
)

$ErrorActionPreference = 'Stop'

$infra = Join-Path $PSScriptRoot 'infra'
$context = Get-AzContext
$env:ARM_SUBSCRIPTION_ID = $context.Subscription.Id

$backend = Get-Content (Join-Path $infra 'backend.hcl') -Raw
$accountName = [regex]::Match($backend, 'storage_account_name\s*=\s*"([^"]+)"').Groups[1].Value
$key = [regex]::Match($backend, 'key\s*=\s*"([^"]+)"').Groups[1].Value
$rgName = "rg-$Prefix-tfstate"

$account = Get-AzStorageAccount -ResourceGroupName $rgName -Name $accountName
$blobService = Get-AzStorageBlobServiceProperty -ResourceGroupName $rgName -StorageAccountName $accountName
$lock = Get-AzResourceLock -ResourceGroupName $rgName -LockName 'protect-terraform-state' -ErrorAction SilentlyContinue
$ctx = New-AzStorageContext -StorageAccountName $accountName -UseConnectedAccount
$blob = Get-AzStorageBlob -Context $ctx -Container 'tfstate' -Blob $key -ErrorAction SilentlyContinue

$checks = @(
    [pscustomobject]@{ Check = 'Shared key access off'; Pass = $account.AllowSharedKeyAccess -eq $false }
    [pscustomobject]@{ Check = 'Blob versioning on'; Pass = $blobService.IsVersioningEnabled -eq $true }
    [pscustomobject]@{ Check = 'Delete lock on state resource group'; Pass = [bool]$lock }
    [pscustomobject]@{ Check = "State blob $key exists"; Pass = [bool]$blob }
)
$checks | Format-Table -AutoSize

if ($SimulateDrift) {
    $tfRg = (& terraform "-chdir=$infra" output -raw resource_group_name)
    Write-Host "Adding a tag to $tfRg outside Terraform..." -ForegroundColor Yellow
    Update-AzTag -ResourceId (Get-AzResourceGroup -Name $tfRg).ResourceId -Tag @{ AddedBy = 'portal' } -Operation Merge | Out-Null
}

& terraform "-chdir=$infra" plan -input=false -detailed-exitcode -lock-timeout=60s
$code = $LASTEXITCODE

if ($checks.Pass -contains $false) {
    Write-Host 'FAIL: the state storage is not set up as expected. See the table above.' -ForegroundColor Red
}
elseif ($code -eq 0) {
    Write-Host 'PASS: state is safe, and Azure matches the code exactly.' -ForegroundColor Green
}
elseif ($code -eq 2) {
    Write-Host 'Drift: Azure differs from the code. The plan above shows what apply would change back.' -ForegroundColor Yellow
}
else {
    Write-Host "FAIL: terraform plan exited with $code." -ForegroundColor Red
}
