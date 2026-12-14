<#
.SYNOPSIS
    Removes the budget and the action group the lab created.

.DESCRIPTION
    Deletes only what deploy.ps1 created, because the budget may sit on a resource group
    you want to keep, such as the one from Lab 07. Add -RemoveResourceGroup to delete the
    whole resource group instead.

.PARAMETER ResourceGroupName
    Resource group the budget was deployed to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.PARAMETER RemoveResourceGroup
    Delete the whole resource group, with everything in it.

.EXAMPLE
    ./cleanup.ps1 -ResourceGroupName rg-lab07

.EXAMPLE
    ./cleanup.ps1 -ResourceGroupName rg-lab08 -RemoveResourceGroup

.NOTES
    Author: Darius James
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [string] $DeploymentName = 'lab08-budget',

    [switch] $RemoveResourceGroup
)

$ErrorActionPreference = 'Stop'

if (-not (Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue)) {
    Write-Warning "Resource group $ResourceGroupName does not exist. Nothing to clean up."
    return
}

if ($RemoveResourceGroup) {
    $count = @(Get-AzResource -ResourceGroupName $ResourceGroupName).Count
    if ($PSCmdlet.ShouldProcess("$ResourceGroupName ($count resources)", 'Delete resource group')) {
        Remove-AzResourceGroup -Name $ResourceGroupName -Force | Out-Null
        Write-Host "Deleted $ResourceGroupName." -ForegroundColor Green
    }
    return
}

$deployment = Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName -ErrorAction SilentlyContinue
if (-not $deployment) {
    Write-Warning "Deployment $DeploymentName not found in $ResourceGroupName. Nothing to clean up."
    return
}

$budgetId = $deployment.Outputs.budgetId.Value
$actionGroupId = $deployment.Outputs.actionGroupId.Value

if ($PSCmdlet.ShouldProcess($budgetId, 'Delete budget')) {
    $response = Invoke-AzRestMethod -Path "$($budgetId)?api-version=2023-11-01" -Method DELETE
    if ($response.StatusCode -notin 200, 204, 404) {
        throw "Could not delete the budget (HTTP $($response.StatusCode)): $($response.Content)"
    }
    Write-Host 'Deleted the budget.' -ForegroundColor Green
}

if ($PSCmdlet.ShouldProcess($actionGroupId, 'Delete action group')) {
    Remove-AzResource -ResourceId $actionGroupId -Force | Out-Null
    Write-Host 'Deleted the action group.' -ForegroundColor Green
}
