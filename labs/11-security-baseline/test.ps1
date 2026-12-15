<#
.SYNOPSIS
    Checks every part of the security baseline and shows what it has already seen.

.DESCRIPTION
    Verifies the activity log diagnostic setting, the security contact and the Defender
    plans, then queries the workspace for the latest administrative operations and shows
    the current secure score.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.PARAMETER Hours
    How far back to look in the activity log.

.EXAMPLE
    ./test.ps1

.EXAMPLE
    ./test.ps1 -Hours 48

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources, Az.Monitor, Az.Security and Az.OperationalInsights,
    and Reader plus Log Analytics Reader.
#>
[CmdletBinding()]
param(
    [string] $DeploymentName = 'lab11-security',

    [ValidateRange(1, 720)]
    [int] $Hours = 24
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzSubscriptionDeployment -Name $DeploymentName).Outputs
$settingName = $outputs.diagnosticSettingName.Value
$expectedPlans = @($outputs.enabledPlans.Value | ForEach-Object { [string]$_ })

$setting = Get-AzSubscriptionDiagnosticSetting -Name $settingName -ErrorAction SilentlyContinue
$contact = Get-AzSecurityContact -ErrorAction SilentlyContinue | Select-Object -First 1
$pricing = Get-AzSecurityPricing

$checks = @(
    [pscustomobject]@{ Check = 'Activity log to workspace'; Pass = [bool]$setting }
    [pscustomobject]@{ Check = 'Security contact set'; Pass = [bool]$contact }
)
foreach ($plan in $expectedPlans) {
    $tier = ($pricing | Where-Object Name -eq $plan).PricingTier
    $checks += [pscustomobject]@{ Check = "Defender plan $plan"; Pass = $tier -eq 'Standard' }
}
$checks | Format-Table -AutoSize

$query = @"
AzureActivity
| where TimeGenerated > ago($($Hours)h)
| where CategoryValue == 'Administrative' and ActivityStatusValue == 'Success'
| summarize Operations = count() by Caller, OperationNameValue
| top 10 by Operations
"@
$result = Invoke-AzOperationalInsightsQuery -WorkspaceId $outputs.workspaceCustomerId.Value -Query $query
if ($result.Results) {
    Write-Host "Most frequent changes in the last $Hours hours:"
    $result.Results | Format-Table Caller, OperationNameValue, Operations -AutoSize
}
else {
    Write-Host 'No activity in the workspace yet. Entries arrive within about 15 minutes of an operation.' -ForegroundColor Yellow
}

$score = Get-AzSecuritySecureScore | Where-Object Name -eq 'ascScore' | Select-Object -First 1
if ($score) {
    Write-Host ("Secure score: {0} of {1} ({2:P0})" -f $score.CurrentScore, $score.MaxScore, $score.Percentage)
}

if ($checks.Pass -contains $false) {
    Write-Host 'FAIL: part of the baseline is missing. See the table above.' -ForegroundColor Red
}
else {
    Write-Host 'PASS: logging, alerting and Defender for Cloud basics are in place.' -ForegroundColor Green
}
