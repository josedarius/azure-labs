<#
.SYNOPSIS
    Deletes everything the lab created.

.DESCRIPTION
    Removes the lab's resource group, including the policy assignments on it. Run it when you
    are done.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.EXAMPLE
    ./cleanup.ps1 -ResourceGroupName rg-lab03

.EXAMPLE
    ./cleanup.ps1 -ResourceGroupName rg-lab03 -WhatIf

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

$rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if (-not $rg) {
    Write-Warning "Resource group $ResourceGroupName does not exist. Nothing to clean up."
    return
}

$count = @(Get-AzResource -ResourceGroupName $ResourceGroupName).Count
if ($PSCmdlet.ShouldProcess("$ResourceGroupName ($count resources)", 'Delete resource group')) {
    Remove-AzResourceGroup -Name $ResourceGroupName -Force | Out-Null
    Write-Host "Deleted $ResourceGroupName." -ForegroundColor Green
}
