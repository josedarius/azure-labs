<#
.SYNOPSIS
    Deploys Lab 08: a monthly budget with cost alerts on a resource group.

.DESCRIPTION
    Creates the resource group if needed, then deploys an action group and a budget with
    alerts at 50% and 90% of actual spend and 100% of forecast spend.

    The lab is most interesting on a resource group that already costs something, for
    example the one from Lab 07 while its App Service plan is still running.

.PARAMETER ResourceGroupName
    Resource group to put the budget on. Created if it does not exist.

.PARAMETER Location
    Region for the resource group, if it has to be created.

.PARAMETER Prefix
    Short prefix for resource names, 3 to 8 lowercase letters or digits.

.PARAMETER Amount
    Monthly budget in the billing currency of the subscription.

.PARAMETER AlertEmail
    Email address that receives the alerts.

.PARAMETER StartDate
    First month of the budget. Defaults to the current month. When you redeploy an existing
    budget in a later month, pass its original start month.

.PARAMETER Tag
    Tags for a new resource group and the action group.

.PARAMETER DeploymentName
    Name of the deployment. test.ps1 and cleanup.ps1 read its outputs.

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab07 -Location westeurope -Prefix lab08 -Amount 20 -AlertEmail you@example.com

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab08 -Location westeurope -Prefix lab08 -Amount 5 -AlertEmail you@example.com -WhatIf

.NOTES
    Author: Darius James
    Needs Az.Accounts and Az.Resources, and Contributor (or Cost Management Contributor
    plus Monitoring Contributor) on the resource group.
    Cost: none. Budgets and action groups with email receivers are free.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [Parameter(Mandatory)]
    [ValidateRange(1, 1000000)]
    [int] $Amount,

    [Parameter(Mandatory)]
    [ValidatePattern('^[^@\s]+@[^@\s]+\.[^@\s]+$')]
    [string] $AlertEmail,

    [datetime] $StartDate,

    [hashtable] $Tag = @{},

    [string] $DeploymentName = 'lab08-budget'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-AzContext)) {
    throw 'Not signed in. Run Connect-AzAccount and select the subscription for the lab.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}

if (-not (Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue)) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, "Create resource group in $Location")) {
        New-AzResourceGroup -Name $ResourceGroupName -Location $Location -Tag $Tag | Out-Null
    }
}

$parameters = @{
    prefix     = $Prefix
    amount     = $Amount
    alertEmail = $AlertEmail
    tags       = $Tag
}
if ($StartDate) { $parameters.startDate = $StartDate.ToString('yyyy-MM-01') }

if (-not $PSCmdlet.ShouldProcess($ResourceGroupName, "Create a monthly budget of $Amount with cost alerts")) { return }

$deployment = New-AzResourceGroupDeployment `
    -Name $DeploymentName `
    -ResourceGroupName $ResourceGroupName `
    -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
    -TemplateParameterObject $parameters

if ($deployment.ProvisioningState -ne 'Succeeded') {
    throw "Deployment finished with state $($deployment.ProvisioningState)."
}

Write-Host "`nBudget $($deployment.Outputs.budgetName.Value) is in place." -ForegroundColor Green
Write-Host "Next: ./test.ps1 -ResourceGroupName $ResourceGroupName"
