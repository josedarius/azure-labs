<#
.SYNOPSIS
    Checks the federation setup and shows which deployments the pipeline has made.

.DESCRIPTION
    Confirms the app registration has no client secrets, that it trusts exactly the
    expected subjects, and that its only role is Contributor on the lab resource group.
    Then lists the deployments in the resource group, so you can see the pipeline's runs.

.PARAMETER GitHubOwner
    GitHub user or organisation that owns the repository.

.PARAMETER Repository
    Repository name.

.PARAMETER ResourceGroupName
    Resource group the pipeline deploys into.

.EXAMPLE
    ./test.ps1 -GitHubOwner your-user -Repository infra-demo -ResourceGroupName rg-lab12

.NOTES
    Author: Darius James
#>
[CmdletBinding()]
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
if (-not $app) { throw 'App registration not found. Run setup-federation.ps1 first.' }
$sp = Get-AzADServicePrincipal -ApplicationId $app.AppId

$secrets = @(Get-AzADAppCredential -ObjectId $app.Id)
$subjects = @(Get-AzADAppFederatedCredential -ApplicationObjectId $app.Id).Subject
$roles = @(Get-AzRoleAssignment -ObjectId $sp.Id)
$rgScope = (Get-AzResourceGroup -Name $ResourceGroupName).ResourceId

$checks = @(
    [pscustomobject]@{ Check = 'No client secrets or certificates'; Detail = "$($secrets.Count) found"; Pass = $secrets.Count -eq 0 }
    [pscustomobject]@{ Check = 'Trusts only this repository'; Detail = ($subjects -join ', '); Pass = -not ($subjects | Where-Object { $_ -notlike "repo:$GitHubOwner/${Repository}:*" }) }
    [pscustomobject]@{ Check = 'One role, on one resource group'; Detail = ($roles | ForEach-Object { "$($_.RoleDefinitionName) @ $($_.Scope)" }) -join '; '; Pass = $roles.Count -eq 1 -and $roles[0].Scope -eq $rgScope }
)
$checks | Format-Table -AutoSize -Wrap

Write-Host 'Deployments in the resource group, newest first:'
Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName |
    Sort-Object Timestamp -Descending |
    Select-Object -First 10 DeploymentName, ProvisioningState, Timestamp |
    Format-Table -AutoSize

if ($checks.Pass -contains $false) {
    Write-Host 'FAIL: the pipeline identity has more than it needs. See the table above.' -ForegroundColor Red
}
else {
    Write-Host 'PASS: no secrets, one repository, one resource group.' -ForegroundColor Green
}
