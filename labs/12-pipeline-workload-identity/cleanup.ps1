<#
.SYNOPSIS
    Removes the pipeline's app registration and the lab resource group.

.PARAMETER GitHubOwner
    GitHub user or organisation that owns the repository.

.PARAMETER Repository
    Repository name.

.PARAMETER ResourceGroupName
    Resource group the pipeline deploys into.

.EXAMPLE
    ./cleanup.ps1 -GitHubOwner your-user -Repository infra-demo -ResourceGroupName rg-lab12

.NOTES
    Author: Darius James
    Repository variables and the environment in GitHub are left for you to delete.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [string] $GitHubOwner,

    [Parameter(Mandatory)]
    [string] $Repository,

    [Parameter(Mandatory)]
    [string] $ResourceGroupName
)

$ErrorActionPreference = 'Stop'

$app = Get-AzADApplication -DisplayName "github-$GitHubOwner-$Repository-infra" | Select-Object -First 1
if ($app -and $PSCmdlet.ShouldProcess($app.DisplayName, 'Delete app registration (removes its service principal and role assignments)')) {
    $sp = Get-AzADServicePrincipal -ApplicationId $app.AppId -ErrorAction SilentlyContinue
    if ($sp) {
        Get-AzRoleAssignment -ObjectId $sp.Id | ForEach-Object { Remove-AzRoleAssignment -InputObject $_ | Out-Null }
    }
    Remove-AzADApplication -ObjectId $app.Id
    Write-Host "Deleted $($app.DisplayName)." -ForegroundColor Green
}

if ((Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue) -and
    $PSCmdlet.ShouldProcess($ResourceGroupName, 'Delete resource group')) {
    Remove-AzResourceGroup -Name $ResourceGroupName -Force | Out-Null
    Write-Host "Deleted $ResourceGroupName." -ForegroundColor Green
}
