<#
.SYNOPSIS
    Shows the budget, what has been spent against it, and which alerts would fire.

.DESCRIPTION
    Reads the budget created by deploy.ps1 and prints the amount, the current and
    forecast spend, and each alert with its threshold and whether it has been crossed.

    Cost data lags by 8 to 24 hours, and a new budget only shows spend after the first
    evaluation, so run it again the next day if everything is still zero.

.PARAMETER ResourceGroupName
    Resource group the budget was deployed to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab07

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Cost Management Reader (or Reader).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [string] $DeploymentName = 'lab08-budget'
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName).Outputs
$budgetId = $outputs.budgetId.Value

$response = Invoke-AzRestMethod -Path "$($budgetId)?api-version=2023-11-01" -Method GET
if ($response.StatusCode -ne 200) {
    throw "Could not read the budget (HTTP $($response.StatusCode)): $($response.Content)"
}
$budget = ($response.Content | ConvertFrom-Json).properties

$spent = [decimal]$budget.currentSpend.amount
$forecast = if ($budget.forecastSpend) { [decimal]$budget.forecastSpend.amount } else { $null }
$unit = $budget.currentSpend.unit

Write-Host ("Budget:    {0:N2} {1} per month, starting {2:yyyy-MM-dd}" -f $budget.amount, $unit, [datetime]$budget.timePeriod.startDate)
Write-Host ("Spent:     {0:N2} {1} ({2:N1}%)" -f $spent, $unit, (100 * $spent / $budget.amount))
if ($null -ne $forecast) {
    Write-Host ("Forecast:  {0:N2} {1} ({2:N1}%)" -f $forecast, $unit, (100 * $forecast / $budget.amount))
}

$rows = foreach ($n in $budget.notifications.PSObject.Properties) {
    $basis = if ($n.Value.thresholdType -eq 'Forecasted') { $forecast } else { $spent }
    $limit = $budget.amount * $n.Value.threshold / 100
    [pscustomobject]@{
        Alert     = $n.Name
        Type      = $n.Value.thresholdType
        Threshold = "$($n.Value.threshold)%"
        At        = '{0:N2} {1}' -f $limit, $unit
        Crossed   = ($null -ne $basis) -and ($basis -ge $limit)
        Enabled   = $n.Value.enabled
    }
}
$rows | Format-Table -AutoSize

if (-not ($rows | Where-Object Enabled)) {
    Write-Host 'FAIL: no alerts are enabled on the budget.' -ForegroundColor Red
}
elseif ($spent -eq 0) {
    Write-Host 'Budget and alerts are in place. No spend recorded yet: cost data arrives with a delay of up to a day.' -ForegroundColor Yellow
}
else {
    Write-Host 'PASS: budget and alerts are in place and tracking spend.' -ForegroundColor Green
}
