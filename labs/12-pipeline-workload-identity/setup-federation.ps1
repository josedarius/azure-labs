<#
.SYNOPSIS
    Creates the Entra ID app, federated credentials and role assignment for the Lab 12 pipeline.

.DESCRIPTION
    Sets up workload identity federation between one GitHub repository and Azure:

      1. A resource group for the pipeline to deploy into.
      2. An Entra ID application and service principal for the pipeline.
      3. Two federated credentials, trusted only for this repository:
           pull requests                      -> used by the what-if job
           the "production" environment       -> used by the deploy job
      4. Contributor on that one resource group, and nothing else.

    No secret is created. Prints the values the workflow needs as repository
    variables, and with -SetGitHubVariables sets them for you with the GitHub CLI.

.PARAMETER GitHubOwner
    GitHub user or organisation that owns the repository.

.PARAMETER Repository
    Repository name, without the owner.

.PARAMETER ResourceGroupName
    Resource group the pipeline deploys into. Created if it does not exist.

.PARAMETER Location
    Region for the resource group.

.PARAMETER EnvironmentName
    GitHub environment the deploy job uses.

.PARAMETER Prefix
    Value for the INFRA_PREFIX variable, 3 to 8 lowercase letters or digits.

.PARAMETER Owner
    Value for the INFRA_OWNER variable, used as the Owner tag.

.PARAMETER SetGitHubVariables
    Set the repository variables with the GitHub CLI (gh), which must be signed in.

.EXAMPLE
    ./setup-federation.ps1 -GitHubOwner your-user -Repository infra-demo -ResourceGroupName rg-lab12 -Location westeurope -Prefix lab12 -Owner you@example.com

.EXAMPLE
    ./setup-federation.ps1 -GitHubOwner your-user -Repository infra-demo -ResourceGroupName rg-lab12 -Location westeurope -Prefix lab12 -Owner you@example.com -SetGitHubVariables

.NOTES
    Author: Darius James
    Needs Az.Accounts and Az.Resources, permission to create app registrations in Entra ID,
    and Owner (or User Access Administrator) on the subscription.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9-]+$')]
    [string] $GitHubOwner,

    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z0-9._-]+$')]
    [string] $Repository,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [ValidateNotNullOrEmpty()]
    [string] $EnvironmentName = 'production',

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Owner,

    [switch] $SetGitHubVariables
)

$ErrorActionPreference = 'Stop'

$context = Get-AzContext
if (-not $context) { throw 'Not signed in. Run Connect-AzAccount first.' }

$repo = "$GitHubOwner/$Repository"
$appName = "github-$GitHubOwner-$Repository-infra"
$issuer = 'https://token.actions.githubusercontent.com'
$audience = 'api://AzureADTokenExchange'

if (-not $PSCmdlet.ShouldProcess($repo, "Trust GitHub Actions to deploy into $ResourceGroupName")) { return }

$rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if (-not $rg) {
    $rg = New-AzResourceGroup -Name $ResourceGroupName -Location $Location
}

$app = Get-AzADApplication -DisplayName $appName | Select-Object -First 1
if (-not $app) {
    $app = New-AzADApplication -DisplayName $appName
    Write-Host "Created app registration $appName."
}
$sp = Get-AzADServicePrincipal -ApplicationId $app.AppId -ErrorAction SilentlyContinue
if (-not $sp) {
    $sp = New-AzADServicePrincipal -ApplicationId $app.AppId
}

# Each subject is one exact claim GitHub puts in the token. Nothing else from this
# repository, and nothing from any other repository, can use this app.
$credentials = @(
    @{ Name = 'pull-requests'; Subject = "repo:${repo}:pull_request" }
    @{ Name = "environment-$EnvironmentName"; Subject = "repo:${repo}:environment:$EnvironmentName" }
)
$existing = @(Get-AzADAppFederatedCredential -ApplicationObjectId $app.Id)
foreach ($c in $credentials) {
    if ($existing.Subject -notcontains $c.Subject) {
        New-AzADAppFederatedCredential -ApplicationObjectId $app.Id -Name $c.Name `
            -Issuer $issuer -Audience $audience -Subject $c.Subject | Out-Null
        Write-Host "Trusted subject $($c.Subject)."
    }
}

# A new service principal can take a few seconds to appear everywhere.
$assigned = $false
for ($attempt = 1; -not $assigned -and $attempt -le 6; $attempt++) {
    try {
        if (-not (Get-AzRoleAssignment -ObjectId $sp.Id -ResourceGroupName $ResourceGroupName -RoleDefinitionName Contributor -ErrorAction SilentlyContinue)) {
            New-AzRoleAssignment -ObjectId $sp.Id -ResourceGroupName $ResourceGroupName -RoleDefinitionName Contributor | Out-Null
        }
        $assigned = $true
    }
    catch {
        Write-Verbose "Role assignment not possible yet (attempt $attempt): $($_.Exception.Message)"
        Start-Sleep -Seconds 10
    }
}
if (-not $assigned) { throw 'Could not assign Contributor to the service principal. Try running the script again in a minute.' }

$variables = [ordered]@{
    AZURE_CLIENT_ID       = $app.AppId
    AZURE_TENANT_ID       = $context.Tenant.Id
    AZURE_SUBSCRIPTION_ID = $context.Subscription.Id
    AZURE_RESOURCE_GROUP  = $ResourceGroupName
    INFRA_PREFIX          = $Prefix
    INFRA_OWNER           = $Owner
}

if ($SetGitHubVariables) {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'GitHub CLI (gh) not found.' }
    foreach ($key in $variables.Keys) {
        gh variable set $key --body $variables[$key] --repo $repo
        if ($LASTEXITCODE -ne 0) { throw "Could not set $key on $repo." }
    }
    Write-Host "Set $($variables.Count) repository variables on $repo." -ForegroundColor Green
}
else {
    Write-Host "`nAdd these as repository variables (Settings > Secrets and variables > Actions > Variables)."
    Write-Host 'They are identifiers, not secrets:'
    $variables.GetEnumerator() | ForEach-Object { '{0} = {1}' -f $_.Key, $_.Value }
}

Write-Host "`nNext: create the '$EnvironmentName' environment in the repository settings and add yourself as a required reviewer." -ForegroundColor Cyan
