<#
.SYNOPSIS
    Deploys Lab 05: a resource group full of deliberately orphaned resources.

.DESCRIPTION
    Creates the resource group if needed and deploys main.bicep: one unattached disk,
    one unused public IP, one NIC without a VM and one unassociated NSG, plus a few
    resources that are in use so the queries have something to tell apart.

.PARAMETER ResourceGroupName
    Resource group for the lab. Created if it does not exist.

.PARAMETER Location
    Azure region.

.PARAMETER Prefix
    Short prefix for resource names, 3 to 8 lowercase letters or digits.

.PARAMETER Tag
    Optional tags for every resource.

.PARAMETER DeploymentName
    Name of the deployment. find-orphans.ps1 reads its outputs.

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab05 -Location westeurope -Prefix lab05

.NOTES
    Author: Darius James
    Cost: a few cents an hour while it exists (public IPs, the NAT gateway and a 4 GB disk).
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[-\w\._\(\)]{1,90}$')]
    [string] $ResourceGroupName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [hashtable] $Tag = @{},

    [string] $DeploymentName = 'lab05-orphans'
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

if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Deploy Lab 05')) {
    $deployment = New-AzResourceGroupDeployment `
        -Name $DeploymentName `
        -ResourceGroupName $ResourceGroupName `
        -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
        -TemplateParameterObject @{ prefix = $Prefix; location = $Location; tags = $Tag }

    if ($deployment.ProvisioningState -ne 'Succeeded') {
        throw "Deployment finished with state $($deployment.ProvisioningState)."
    }

    Write-Host "`nDeployed. Resource Graph can take a minute or two to catch up." -ForegroundColor Green
    Write-Host "Next: ./find-orphans.ps1 -ResourceGroupName $ResourceGroupName"
}
