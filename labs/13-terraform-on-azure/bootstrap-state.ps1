<#
.SYNOPSIS
    Creates a secure home for Terraform state in Azure Storage and writes backend.hcl.

.DESCRIPTION
    Terraform state is the most sensitive file in your infrastructure code: it maps every
    resource and can contain secrets. This script creates a storage account for it with:

      - shared key access off, so state is only reachable with Entra ID
      - blob versioning and 30 days of soft delete, so a bad write can be rolled back
      - a CanNotDelete lock on the resource group
      - Storage Blob Data Contributor for you (or the principal you name), nothing broader

    It then writes infra/backend.hcl, the partial backend configuration Terraform reads
    at init. State locking needs nothing extra: the azurerm backend takes a lease on the
    state blob for every operation that writes.

.PARAMETER Prefix
    Short prefix, 3 to 8 lowercase letters or digits.

.PARAMETER Location
    Region for the state resource group and storage account.

.PARAMETER Environment
    Environment whose state key to write into backend.hcl.

.PARAMETER Sku
    Storage redundancy. Use Standard_ZRS or Standard_GZRS for real estates where the region supports it.

.PARAMETER PrincipalId
    Object ID to grant access to state. Defaults to the signed-in user.

.EXAMPLE
    ./bootstrap-state.ps1 -Prefix lab13 -Location westeurope

.EXAMPLE
    ./bootstrap-state.ps1 -Prefix lab13 -Location westeurope -Sku Standard_ZRS -Environment prod

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Az.Storage, and Owner on the subscription
    (it creates a role assignment and a lock).
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [ValidateSet('dev', 'test', 'prod')]
    [string] $Environment = 'dev',

    [ValidateSet('Standard_LRS', 'Standard_ZRS', 'Standard_GRS', 'Standard_GZRS')]
    [string] $Sku = 'Standard_LRS',

    [string] $PrincipalId
)

$ErrorActionPreference = 'Stop'

$context = Get-AzContext
if (-not $context) { throw 'Not signed in. Run Connect-AzAccount first.' }

$rgName = "rg-$Prefix-tfstate"
# Globally unique but stable for this subscription and prefix.
$hash = [System.BitConverter]::ToString(
    [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes("$($context.Subscription.Id)/$Prefix"))
).Replace('-', '').ToLower().Substring(0, 8)
$accountName = "st$($Prefix)tf$hash"
$container = 'tfstate'

if (-not $PrincipalId) { $PrincipalId = (Get-AzADUser -SignedIn).Id }

if (-not $PSCmdlet.ShouldProcess("$rgName/$accountName", 'Create Terraform state storage')) { return }

if (-not (Get-AzResourceGroup -Name $rgName -ErrorAction SilentlyContinue)) {
    New-AzResourceGroup -Name $rgName -Location $Location -Tag @{ Purpose = 'terraform-state' } | Out-Null
}

$account = Get-AzStorageAccount -ResourceGroupName $rgName -Name $accountName -ErrorAction SilentlyContinue
if (-not $account) {
    $account = New-AzStorageAccount -ResourceGroupName $rgName -Name $accountName -Location $Location `
        -SkuName $Sku -Kind StorageV2 -MinimumTlsVersion TLS1_2 -EnableHttpsTrafficOnly $true `
        -AllowBlobPublicAccess $false -AllowSharedKeyAccess $false
    Write-Host "Created $accountName."
}

Update-AzStorageBlobServiceProperty -ResourceGroupName $rgName -StorageAccountName $accountName -IsVersioningEnabled $true | Out-Null
Enable-AzStorageBlobDeleteRetentionPolicy -ResourceGroupName $rgName -StorageAccountName $accountName -RetentionDays 30 | Out-Null
Enable-AzStorageContainerDeleteRetentionPolicy -ResourceGroupName $rgName -StorageAccountName $accountName -RetentionDays 30 | Out-Null

if (-not (Get-AzRmStorageContainer -ResourceGroupName $rgName -StorageAccountName $accountName -Name $container -ErrorAction SilentlyContinue)) {
    New-AzRmStorageContainer -ResourceGroupName $rgName -StorageAccountName $accountName -Name $container | Out-Null
}

if (-not (Get-AzRoleAssignment -ObjectId $PrincipalId -Scope $account.Id -RoleDefinitionName 'Storage Blob Data Contributor' -ErrorAction SilentlyContinue)) {
    New-AzRoleAssignment -ObjectId $PrincipalId -Scope $account.Id -RoleDefinitionName 'Storage Blob Data Contributor' | Out-Null
    Write-Host 'Granted Storage Blob Data Contributor on the state account. It can take a few minutes to apply.'
}

if (-not (Get-AzResourceLock -ResourceGroupName $rgName -LockName 'protect-terraform-state' -ErrorAction SilentlyContinue)) {
    New-AzResourceLock -ResourceGroupName $rgName -LockName 'protect-terraform-state' -LockLevel CanNotDelete `
        -LockNotes 'Terraform state. Remove only after the infrastructure it describes is gone.' -Force | Out-Null
}

$backend = @"
# Written by bootstrap-state.ps1. Do not commit: it names your subscription's storage account.
storage_account_name = "$accountName"
container_name       = "$container"
key                  = "lab13/$Environment.tfstate"
"@
Set-Content -Path (Join-Path $PSScriptRoot 'infra/backend.hcl') -Value $backend -Encoding utf8

Write-Host "`nState storage ready: $accountName/$container, key lab13/$Environment.tfstate." -ForegroundColor Green
Write-Host "Next: ./deploy.ps1 -Prefix $Prefix -Location $Location -Environment $Environment -Owner you@example.com"
