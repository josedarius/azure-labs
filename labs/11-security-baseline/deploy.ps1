<#
.SYNOPSIS
    Deploys Lab 11: central logging, an RBAC change alert and Defender for Cloud basics.

.DESCRIPTION
    Runs a subscription-scope deployment that creates a security resource group with a
    Log Analytics workspace, sends the subscription activity log to it, adds an alert on
    every role assignment change, sets the Defender for Cloud security contact, and
    switches on the Defender plans you name.

.PARAMETER Prefix
    Short prefix for resource names, 3 to 8 lowercase letters or digits.

.PARAMETER Location
    Region for the resource group and workspace.

.PARAMETER AlertEmail
    Email address for security alerts.

.PARAMETER RetentionDays
    Days to keep logs, 30 to 730.

.PARAMETER DefenderPlan
    Defender for Cloud plans to enable, for example KeyVaults, Arm, StorageAccounts.
    Each plan is billed per protected resource. Leave empty to use only the free
    foundational posture management.

.PARAMETER DeploymentName
    Name of the deployment. test.ps1 and cleanup.ps1 read its outputs.

.EXAMPLE
    ./deploy.ps1 -Prefix lab11 -Location westeurope -AlertEmail you@example.com

.EXAMPLE
    ./deploy.ps1 -Prefix lab11 -Location westeurope -AlertEmail you@example.com -DefenderPlan KeyVaults, Arm

.NOTES
    Author: Darius James
    Needs Az.Accounts and Az.Resources, the Bicep CLI, and Owner on the subscription
    (Security Admin is enough for the Defender parts).
    Cost: log ingestion is billed per GB, and each Defender plan per resource.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory)]
    [ValidatePattern('^[^@\s]+@[^@\s]+\.[^@\s]+$')]
    [string] $AlertEmail,

    [ValidateRange(30, 730)]
    [int] $RetentionDays = 90,

    [ValidateSet('VirtualMachines', 'SqlServers', 'AppServices', 'StorageAccounts', 'SqlServerVirtualMachines',
        'KeyVaults', 'Arm', 'OpenSourceRelationalDatabases', 'CosmosDbs', 'Containers', 'CloudPosture', 'Api')]
    [string[]] $DefenderPlan = @(),

    [string] $DeploymentName = 'lab11-security'
)

$ErrorActionPreference = 'Stop'

$context = Get-AzContext
if (-not $context) {
    throw 'Not signed in. Run Connect-AzAccount and select the subscription for the lab.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}

# Storage uses the current plan, which needs its sub-plan named.
$plans = @(foreach ($name in $DefenderPlan) {
        if ($name -eq 'StorageAccounts') { @{ name = $name; subPlan = 'DefenderForStorageV2' } }
        else { @{ name = $name } }
    })

if ($plans.Count -gt 0) {
    Write-Warning "These Defender plans are billed per protected resource: $($DefenderPlan -join ', ')."
}

$target = "subscription $($context.Subscription.Name)"
if (-not $PSCmdlet.ShouldProcess($target, 'Deploy the security baseline')) { return }

$deployment = New-AzSubscriptionDeployment `
    -Name $DeploymentName `
    -Location $Location `
    -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
    -TemplateParameterObject @{
    prefix        = $Prefix
    location      = $Location
    alertEmail    = $AlertEmail
    retentionDays = $RetentionDays
    defenderPlans = $plans
}

if ($deployment.ProvisioningState -ne 'Succeeded') {
    throw "Deployment finished with state $($deployment.ProvisioningState)."
}

Write-Host "`nSecurity baseline in place for $target." -ForegroundColor Green
Write-Host 'Activity log entries reach the workspace within about 15 minutes.'
Write-Host 'Next: ./test.ps1'
