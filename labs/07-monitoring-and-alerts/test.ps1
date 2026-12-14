<#
.SYNOPSIS
    Sends traffic to the web app and checks that telemetry, availability results and alerts are in place.

.DESCRIPTION
    1. Calls the web app a number of times.
    2. Queries the Log Analytics workspace until the requests show up. They can only
       arrive if the app authenticated to Application Insights with its managed identity.
    3. Checks for availability test results.
    4. Checks that both alert rules exist and are enabled.

    Telemetry takes a few minutes to arrive, so the script waits and retries.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.PARAMETER Requests
    Number of requests to send.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab07

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Az.OperationalInsights.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [ValidateRange(1, 200)]
    [int] $Requests = 20,

    [string] $DeploymentName = 'lab07-monitoring'
)

$ErrorActionPreference = 'Stop'

$o = (Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName).Outputs
$url = $o.webAppUrl.Value
$workspaceId = $o.workspaceId.Value

Write-Host "Sending $Requests requests to $url ..."
$codes = for ($i = 0; $i -lt $Requests; $i++) {
    try {
        Invoke-WebRequest -Uri $url -TimeoutSec 60 -SkipHttpErrorCheck | Select-Object -ExpandProperty StatusCode
    }
    catch {
        0
    }
}
$codes | Group-Object | ForEach-Object { Write-Host "  HTTP $($_.Name): $($_.Count)" }

function Invoke-Kql {
    param([string] $Query)
    (Invoke-AzOperationalInsightsQuery -WorkspaceId $workspaceId -Query $Query).Results
}

Write-Host 'Waiting for telemetry to arrive (up to 10 minutes)...'
$requestRows = $null
for ($attempt = 1; $attempt -le 20; $attempt++) {
    $requestRows = Invoke-Kql 'AppRequests | where TimeGenerated > ago(1h) | summarize Total = count(), Failed = countif(Success == false)'
    if ($requestRows -and [int]$requestRows.Total -gt 0) { break }
    Start-Sleep -Seconds 30
}
$availability = Invoke-Kql 'AppAvailabilityResults | where TimeGenerated > ago(1h) | summarize Runs = count(), Passed = countif(Success == true)'

$metricAlert = Get-AzResource -ResourceGroupName $ResourceGroupName -ResourceType 'Microsoft.Insights/metricAlerts' -ExpandProperties
$logAlert = Get-AzResource -ResourceGroupName $ResourceGroupName -ResourceType 'Microsoft.Insights/scheduledQueryRules' -ExpandProperties

$results = @(
    [pscustomobject]@{ Check = 'Requests reach Application Insights'; Result = "$($requestRows.Total) requests, $($requestRows.Failed) failed"; Pass = [int]$requestRows.Total -gt 0 }
    [pscustomobject]@{ Check = 'Availability test is running'; Result = "$($availability.Runs) runs, $($availability.Passed) passed"; Pass = [int]$availability.Runs -gt 0 }
    [pscustomobject]@{ Check = 'Availability alert enabled'; Result = [string]$metricAlert.Properties.enabled; Pass = [bool]$metricAlert.Properties.enabled }
    [pscustomobject]@{ Check = 'Failed requests alert enabled'; Result = [string]$logAlert.Properties.enabled; Pass = [bool]$logAlert.Properties.enabled }
)
$results | Format-Table -AutoSize

if ($results.Pass -contains $false) {
    Write-Host 'Not everything is in place yet. Availability results start after the first test run (about 5 minutes). Try again shortly.' -ForegroundColor Yellow
}
else {
    Write-Host 'PASS: telemetry is flowing with the managed identity, and the alerts are armed.' -ForegroundColor Green
}
