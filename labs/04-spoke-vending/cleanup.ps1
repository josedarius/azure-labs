<#
.SYNOPSIS
    Deletes the hub and every vended spoke from lab 04.

.DESCRIPTION
    Reads the resource groups from the deployment outputs and removes them, spokes
    first, then the hub.

.PARAMETER DeploymentName
    Name of the subscription deployment used by deploy.ps1.

.EXAMPLE
    ./cleanup.ps1 -WhatIf

.EXAMPLE
    ./cleanup.ps1

.NOTES
    Author: Darius James
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [string] $DeploymentName = 'lab04-spoke-vending'
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzSubscriptionDeployment -Name $DeploymentName).Outputs
$groups = @($outputs.spokeResourceGroups.Value | ForEach-Object { $_.ToString() }) + $outputs.hubResourceGroupName.Value

foreach ($g in $groups) {
    if (-not (Get-AzResourceGroup -Name $g -ErrorAction SilentlyContinue)) { continue }
    if ($PSCmdlet.ShouldProcess($g, 'Delete resource group')) {
        Remove-AzResourceGroup -Name $g -Force | Out-Null
        Write-Host "Deleted $g." -ForegroundColor Green
    }
}
