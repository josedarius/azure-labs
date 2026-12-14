<#
.SYNOPSIS
    Deploys Lab 03: guardrails with Azure Policy.

.DESCRIPTION
    Creates the lab's resource group if needed and assigns three built-in policies
    to it: allowed locations, a required tag, and HTTPS-only storage accounts.

    Assigning policies needs Owner or Resource Policy Contributor on the resource
    group. Contributor is not enough, which is a good lesson in itself.

.PARAMETER ResourceGroupName
    Resource group for the lab. Created if it does not exist.

.PARAMETER Location
    Region of the resource group.

.PARAMETER Prefix
    Short prefix for the policy assignment names, 3 to 8 lowercase letters or digits.

.PARAMETER AllowedLocation
    Regions resources may be created in. Defaults to the resource group's region.

.PARAMETER RequiredTagName
    Tag every resource must carry.

.PARAMETER EnforcementMode
    Default denies non-compliant deployments. DoNotEnforce only reports them.

.PARAMETER DeploymentName
    Name of the deployment. test.ps1 reads its outputs.

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab03 -Location westeurope -Prefix lab03

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab03 -Location westeurope -Prefix lab03 `
        -AllowedLocation westeurope, northeurope -RequiredTagName CostCenter

.NOTES
    Author: Darius James
    Lab guide: https://github.com/josedarius/azure-labs/tree/main/labs/03-policy-guardrails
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

    [string[]] $AllowedLocation,

    [ValidateNotNullOrEmpty()]
    [string] $RequiredTagName = 'Owner',

    [ValidateSet('Default', 'DoNotEnforce')]
    [string] $EnforcementMode = 'Default',

    [string] $DeploymentName = 'lab03-policy'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-AzContext)) {
    throw 'Not signed in. Run Connect-AzAccount and select the subscription for the lab.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}

if (-not $AllowedLocation) { $AllowedLocation = @($Location) }

if (-not (Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue)) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, "Create resource group in $Location")) {
        New-AzResourceGroup -Name $ResourceGroupName -Location $Location | Out-Null
    }
}

$parameters = @{
    prefix           = $Prefix
    allowedLocations = $AllowedLocation
    requiredTagName  = $RequiredTagName
    enforcementMode  = $EnforcementMode
}

if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Assign Lab 03 policies')) {
    $deployment = New-AzResourceGroupDeployment `
        -Name $DeploymentName `
        -ResourceGroupName $ResourceGroupName `
        -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
        -TemplateParameterObject $parameters

    if ($deployment.ProvisioningState -ne 'Succeeded') {
        throw "Deployment finished with state $($deployment.ProvisioningState)."
    }

    Write-Host "`nPolicies assigned. New assignments can take 5 to 30 minutes to take effect." -ForegroundColor Green
    Write-Host "Then run: ./test.ps1 -ResourceGroupName $ResourceGroupName"
}
