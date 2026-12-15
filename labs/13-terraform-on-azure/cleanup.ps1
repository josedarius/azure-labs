<#
.SYNOPSIS
    Destroys the Lab 13 infrastructure and, if asked, the state storage.

.DESCRIPTION
    Runs terraform destroy first, while the state still exists. With -RemoveState it then
    removes the delete lock and the state resource group. Doing it in the other order
    leaves resources that Terraform no longer knows about.

.PARAMETER Prefix
    Prefix used by bootstrap-state.ps1.

.PARAMETER RemoveState
    Also delete the state storage account and its resource group.

.EXAMPLE
    ./cleanup.ps1 -Prefix lab13

.EXAMPLE
    ./cleanup.ps1 -Prefix lab13 -RemoveState

.NOTES
    Author: Darius James
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [switch] $RemoveState
)

$ErrorActionPreference = 'Stop'

$infra = Join-Path $PSScriptRoot 'infra'
$env:ARM_SUBSCRIPTION_ID = (Get-AzContext).Subscription.Id

if ((Test-Path (Join-Path $infra 'backend.hcl')) -and $PSCmdlet.ShouldProcess('Lab 13 infrastructure', 'terraform destroy')) {
    & terraform "-chdir=$infra" init -input=false -reconfigure -backend-config=backend.hcl | Out-Null
    & terraform "-chdir=$infra" destroy -input=false -auto-approve
    if ($LASTEXITCODE -ne 0) { throw 'terraform destroy failed. The state is untouched; fix the error and run again.' }
}

$rgName = "rg-$Prefix-tfstate"
if ($RemoveState -and (Get-AzResourceGroup -Name $rgName -ErrorAction SilentlyContinue) -and
    $PSCmdlet.ShouldProcess($rgName, 'Remove lock and delete Terraform state')) {
    Remove-AzResourceLock -ResourceGroupName $rgName -LockName 'protect-terraform-state' -Force | Out-Null
    Remove-AzResourceGroup -Name $rgName -Force | Out-Null
    Remove-Item (Join-Path $infra 'backend.hcl'), (Join-Path $infra 'lab.auto.tfvars.json') -ErrorAction SilentlyContinue
    Write-Host "Deleted $rgName." -ForegroundColor Green
}
