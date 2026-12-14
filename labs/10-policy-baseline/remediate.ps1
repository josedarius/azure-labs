<#
.SYNOPSIS
    Adds missing inherited tags to existing resources.

.DESCRIPTION
    The Modify policies in the baseline add tags to new and updated resources automatically.
    Resources that already existed are only fixed by a remediation task. This script starts
    one task per inherited tag.

.PARAMETER ManagementGroupId
    Management group the baseline is assigned to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./remediate.ps1 -ManagementGroupId lab10-corp -WhatIf

.EXAMPLE
    ./remediate.ps1 -ManagementGroupId lab10-corp

.NOTES
    Author: Darius James
    Needs Az.Resources and Az.PolicyInsights, and Resource Policy Contributor on the management group.
    The toolkit has a more general version: powershell/governance/Start-TagRemediation.ps1.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ManagementGroupId,

    [string] $DeploymentName = 'lab10-baseline'
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzManagementGroupDeployment -ManagementGroupId $ManagementGroupId -Name $DeploymentName).Outputs
$assignmentId = $outputs.assignmentId.Value
$references = @($outputs.inheritReferenceIds.Value | ForEach-Object { [string]$_ })

foreach ($reference in $references) {
    $name = "lab10-$reference-$(Get-Date -Format 'yyyyMMddHHmm')"
    if ($PSCmdlet.ShouldProcess($reference, 'Start remediation task')) {
        $task = Start-AzPolicyRemediation `
            -ManagementGroupName $ManagementGroupId `
            -Name $name `
            -PolicyAssignmentId $assignmentId `
            -PolicyDefinitionReferenceId $reference
        Write-Host "Started $($task.Name) for $reference." -ForegroundColor Green
    }
}

Write-Host "Follow progress with: Get-AzPolicyRemediation -ManagementGroupName $ManagementGroupId"
