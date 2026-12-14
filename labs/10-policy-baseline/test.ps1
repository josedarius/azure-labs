<#
.SYNOPSIS
    Shows what the baseline found, rule by rule.

.DESCRIPTION
    Checks that the assignment exists and reads compliance results for it from Azure
    Resource Graph, grouped by rule (policy definition reference). With -ScanSubscriptionId
    it first asks Azure to evaluate a subscription now instead of waiting for the next cycle.

.PARAMETER ManagementGroupId
    Management group the baseline is assigned to.

.PARAMETER ScanSubscriptionId
    Optional subscription below the management group to evaluate on demand. The scan can
    take several minutes.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./test.ps1 -ManagementGroupId lab10-corp

.EXAMPLE
    ./test.ps1 -ManagementGroupId lab10-corp -ScanSubscriptionId 00000000-0000-0000-0000-000000000000

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources, Az.ResourceGraph and Az.PolicyInsights, and Reader on
    the management group.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ManagementGroupId,

    [ValidatePattern('^[0-9a-fA-F-]{36}$')]
    [string] $ScanSubscriptionId,

    [string] $DeploymentName = 'lab10-baseline'
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzManagementGroupDeployment -ManagementGroupId $ManagementGroupId -Name $DeploymentName).Outputs
$assignmentId = $outputs.assignmentId.Value

if ($ScanSubscriptionId) {
    Write-Host "Evaluating subscription $ScanSubscriptionId now. This can take a few minutes..."
    $current = (Get-AzContext).Subscription.Id
    try {
        Set-AzContext -SubscriptionId $ScanSubscriptionId | Out-Null
        Start-AzPolicyComplianceScan
    }
    finally {
        Set-AzContext -SubscriptionId $current | Out-Null
    }
}

$query = @"
policyresources
| where type =~ 'microsoft.policyinsights/policystates'
| where tolower(properties.policyAssignmentId) == tolower('$assignmentId')
| extend rule = tostring(properties.policyDefinitionReferenceId), state = tostring(properties.complianceState)
| summarize Compliant = countif(state =~ 'Compliant'), NonCompliant = countif(state =~ 'NonCompliant') by rule
| order by NonCompliant desc, rule asc
"@

$page = Search-AzGraph -Query $query -ManagementGroup $ManagementGroupId -First 1000
$rows = if ($null -ne $page.Data) { $page.Data } else { $page }

if (-not $rows) {
    Write-Host 'No compliance results yet. New assignments are evaluated within about 30 minutes, or run with -ScanSubscriptionId.' -ForegroundColor Yellow
    return
}

$rows | Select-Object @{ n = 'Rule'; e = { $_.rule } }, Compliant, NonCompliant | Format-Table -AutoSize

$total = ($rows | Measure-Object -Property NonCompliant -Sum).Sum
if ($total -gt 0) {
    Write-Host "$total non-compliant results. Fix them, or run ./remediate.ps1 for the missing tags, before switching enforcement on." -ForegroundColor Yellow
}
else {
    Write-Host 'PASS: everything below the management group meets the baseline. Safe to enforce.' -ForegroundColor Green
}
