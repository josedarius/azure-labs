<#
.SYNOPSIS
    Removes what Lab 11 created and switches the lab's Defender plans back to Free.

.DESCRIPTION
    Deletes the activity log diagnostic setting and the security resource group (workspace,
    action group and alert), and sets every Defender plan the lab enabled back to the Free
    tier. The security contact is left in place, because it is useful on any subscription.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./cleanup.ps1

.NOTES
    Author: Darius James
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [string] $DeploymentName = 'lab11-security'
)

$ErrorActionPreference = 'Stop'

$deployment = Get-AzSubscriptionDeployment -Name $DeploymentName -ErrorAction SilentlyContinue
if (-not $deployment) {
    Write-Warning "Deployment $DeploymentName not found. Nothing to clean up."
    return
}
$outputs = $deployment.Outputs

if ($PSCmdlet.ShouldProcess($outputs.diagnosticSettingName.Value, 'Remove activity log diagnostic setting')) {
    Remove-AzSubscriptionDiagnosticSetting -Name $outputs.diagnosticSettingName.Value -ErrorAction SilentlyContinue | Out-Null
}

foreach ($plan in @($outputs.enabledPlans.Value | ForEach-Object { [string]$_ })) {
    if ($PSCmdlet.ShouldProcess($plan, 'Set Defender plan to Free')) {
        Set-AzSecurityPricing -Name $plan -PricingTier Free | Out-Null
    }
}

$rg = $outputs.resourceGroupName.Value
if ((Get-AzResourceGroup -Name $rg -ErrorAction SilentlyContinue) -and $PSCmdlet.ShouldProcess($rg, 'Delete resource group')) {
    Remove-AzResourceGroup -Name $rg -Force | Out-Null
}

Write-Host 'Lab 11 removed. The security contact stays, on purpose.' -ForegroundColor Green
