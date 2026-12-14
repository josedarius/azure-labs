<#
.SYNOPSIS
    Deploys Lab 02: Azure Firewall in the hub with forced routing.

.DESCRIPTION
    Creates the resource group if needed and deploys main.bicep into it. Every value
    comes from parameters, so nothing in the template is tied to a particular
    subscription or region.

    Azure Firewall takes 10 to 15 minutes to deploy, so the whole lab takes about
    20 minutes. The firewall is billed by the hour from the moment it exists.

    Needs PowerShell 7, the Az.Accounts and Az.Resources modules, and the Bicep CLI
    on the PATH. Sign in with Connect-AzAccount and select the subscription first.

.PARAMETER ResourceGroupName
    Resource group for the lab. Created if it does not exist.

.PARAMETER Location
    Azure region, for example westeurope or germanywestcentral.

.PARAMETER Prefix
    Short prefix for resource names, 3 to 8 lowercase letters or digits.

.PARAMETER AdminUsername
    Admin user for the test VM.

.PARAMETER SshPublicKeyPath
    Path to an SSH public key file, for example ~/.ssh/id_ed25519.pub.

.PARAMETER DeploymentName
    Name of the deployment. test.ps1 reads its outputs, so keep the two in sync.

.PARAMETER Tag
    Optional tags for every resource, for example @{ Owner = 'me@example.com'; Environment = 'lab' }.

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab02 -Location westeurope -Prefix lab02 `
        -AdminUsername labadmin -SshPublicKeyPath ~/.ssh/id_ed25519.pub

.NOTES
    Author: Darius James
    Lab guide: https://github.com/josedarius/azure-labs/tree/main/labs/02-hub-firewall-forced-routing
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
    [ValidateNotNullOrEmpty()]
    [string] $AdminUsername,

    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -Path $_ -PathType Leaf })]
    [string] $SshPublicKeyPath,

    [string] $DeploymentName = 'lab02-hub-firewall',

    [hashtable] $Tag = @{}
)

$ErrorActionPreference = 'Stop'

if (-not (Get-AzContext)) {
    throw 'Not signed in. Run Connect-AzAccount and select the subscription for the lab.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}

$context = Get-AzContext
Write-Host "Subscription: $($context.Subscription.Name) ($($context.Subscription.Id))"

if (-not (Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue)) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, "Create resource group in $Location")) {
        New-AzResourceGroup -Name $ResourceGroupName -Location $Location -Tag $Tag | Out-Null
    }
}

$parameters = @{
    prefix        = $Prefix
    location      = $Location
    adminUsername = $AdminUsername
    sshPublicKey  = (Get-Content -Path $SshPublicKeyPath -Raw).Trim()
    tags          = $Tag
}

if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Deploy Lab 02')) {
    $deployment = New-AzResourceGroupDeployment `
        -Name $DeploymentName `
        -ResourceGroupName $ResourceGroupName `
        -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
        -TemplateParameterObject $parameters

    if ($deployment.ProvisioningState -ne 'Succeeded') {
        throw "Deployment finished with state $($deployment.ProvisioningState)."
    }

    [pscustomobject]@{
        FirewallPublicIp  = $deployment.Outputs.firewallPublicIp.Value
        FirewallPrivateIp = $deployment.Outputs.firewallPrivateIp.Value
        TestVms           = ($deployment.Outputs.vmNames.Value | ForEach-Object { $_.ToString() }) -join ', '
    }

    Write-Host "`nDeployed. Next: ./test.ps1 -ResourceGroupName $ResourceGroupName" -ForegroundColor Green
}
