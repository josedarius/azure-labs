<#
.SYNOPSIS
    Deletes everything the lab created.

.DESCRIPTION
    Removes the lab's resource group and the storage account in it.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.EXAMPLE
    ./cleanup.ps1 -ResourceGroupName rg-lab09

.NOTES
    Author: Darius James
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName
)

$ErrorActionPreference = 'Stop'

if (-not (Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue)) {
    Write-Warning "Resource group $ResourceGroupName does not exist. Nothing to clean up."
    return
}

$count = @(Get-AzResource -ResourceGroupName $ResourceGroupName).Count
if ($PSCmdlet.ShouldProcess("$ResourceGroupName ($count resources)", 'Delete resource group')) {
    Remove-AzResourceGroup -Name $ResourceGroupName -Force | Out-Null
    Write-Host "Deleted $ResourceGroupName." -ForegroundColor Green
}
