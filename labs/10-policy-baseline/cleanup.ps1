<#
.SYNOPSIS
    Removes the baseline assignment, its role assignment and the initiative.

.DESCRIPTION
    Deletes what deploy.ps1 created at the management group. The management group itself,
    and anything you moved into it, is left alone.

.PARAMETER ManagementGroupId
    Management group the baseline is assigned to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./cleanup.ps1 -ManagementGroupId lab10-corp

.NOTES
    Author: Darius James
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ManagementGroupId,

    [string] $DeploymentName = 'lab10-baseline'
)

$ErrorActionPreference = 'Stop'

$deployment = Get-AzManagementGroupDeployment -ManagementGroupId $ManagementGroupId -Name $DeploymentName -ErrorAction SilentlyContinue
if (-not $deployment) {
    Write-Warning "Deployment $DeploymentName not found at $ManagementGroupId. Nothing to clean up."
    return
}

$outputs = $deployment.Outputs
$scope = "/providers/Microsoft.Management/managementGroups/$ManagementGroupId"

if ($PSCmdlet.ShouldProcess($outputs.assignmentId.Value, 'Remove role assignment, policy assignment and initiative')) {
    Get-AzRoleAssignment -ObjectId $outputs.principalId.Value -Scope $scope -ErrorAction SilentlyContinue |
        Where-Object Scope -eq $scope |
        ForEach-Object { Remove-AzRoleAssignment -InputObject $_ | Out-Null }

    Remove-AzPolicyAssignment -Id $outputs.assignmentId.Value | Out-Null
    Remove-AzPolicySetDefinition -Id $outputs.initiativeId.Value -Force | Out-Null

    Write-Host "Removed the landing zone baseline from $ManagementGroupId." -ForegroundColor Green
}
