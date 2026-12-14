<#
.SYNOPSIS
    Deploys Lab 10: the landing zone policy baseline, as code, at a management group.

.DESCRIPTION
    Creates a custom initiative with the baseline guardrails, assigns it to the management
    group, and gives the assignment's managed identity the rights it needs to add inherited
    tags. Enforcement is off by default: everything is evaluated and reported, nothing is
    denied, until you deploy again with -EnforcementMode Default.

.PARAMETER ManagementGroupId
    ID (not display name) of the management group to assign the baseline to.

.PARAMETER Location
    Region for the deployment record and the assignment's managed identity.

.PARAMETER AllowedLocation
    Regions resources and resource groups may be created in.

.PARAMETER RequiredTag
    Tags every resource group must carry.

.PARAMETER StorageEffect
    Audit or Deny for the storage rules.

.PARAMETER EnforcementMode
    DoNotEnforce (report only) or Default (enforce).

.PARAMETER DeploymentName
    Name of the deployment. test.ps1, remediate.ps1 and cleanup.ps1 read its outputs.

.EXAMPLE
    ./deploy.ps1 -ManagementGroupId lab10-corp -Location westeurope -AllowedLocation westeurope, northeurope

.EXAMPLE
    ./deploy.ps1 -ManagementGroupId lab10-corp -Location westeurope -AllowedLocation westeurope -StorageEffect Deny -EnforcementMode Default

.NOTES
    Author: Darius James
    Needs Az.Accounts and Az.Resources, the Bicep CLI, and Owner (or Resource Policy
    Contributor plus User Access Administrator) on the management group.
    Cost: none. Azure Policy is free for Azure resources.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ManagementGroupId,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string[]] $AllowedLocation,

    [ValidateNotNullOrEmpty()]
    [string[]] $RequiredTag = @('Owner', 'CostCenter', 'Environment'),

    [ValidateSet('Audit', 'Deny')]
    [string] $StorageEffect = 'Audit',

    [ValidateSet('Default', 'DoNotEnforce')]
    [string] $EnforcementMode = 'DoNotEnforce',

    [string] $DeploymentName = 'lab10-baseline'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-AzContext)) {
    throw 'Not signed in. Run Connect-AzAccount first.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}
if (-not (Get-AzManagementGroup -GroupName $ManagementGroupId -ErrorAction SilentlyContinue)) {
    throw "Management group '$ManagementGroupId' not found. Use its ID, not its display name."
}

if (-not $PSCmdlet.ShouldProcess($ManagementGroupId, "Assign the landing zone baseline ($EnforcementMode)")) { return }

$deployment = New-AzManagementGroupDeployment `
    -Name $DeploymentName `
    -ManagementGroupId $ManagementGroupId `
    -Location $Location `
    -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
    -TemplateParameterObject @{
    allowedLocations = $AllowedLocation
    requiredTags     = $RequiredTag
    storageEffect    = $StorageEffect
    enforcementMode  = $EnforcementMode
    location         = $Location
}

if ($deployment.ProvisioningState -ne 'Succeeded') {
    throw "Deployment finished with state $($deployment.ProvisioningState)."
}

Write-Host "`nBaseline assigned to $ManagementGroupId with enforcement $EnforcementMode." -ForegroundColor Green
Write-Host 'The first compliance results appear after the next evaluation cycle, usually within 30 minutes.'
Write-Host "Next: ./test.ps1 -ManagementGroupId $ManagementGroupId"
