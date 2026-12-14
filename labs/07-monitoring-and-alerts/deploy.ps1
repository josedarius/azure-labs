<#
.SYNOPSIS
    Deploys Lab 07: the lab 06 web app with Application Insights, an availability test and alerts.

.DESCRIPTION
    1. Deploys main.bicep: the lab 06 app and storage, plus a Log Analytics workspace,
       Application Insights with local auth off, an availability test, two alerts and
       an action group that emails you.
    2. Uploads the app code from ./app. App Service builds it on deployment.
    3. Uploads the test blob with your own Entra ID sign-in. No keys are used.

.PARAMETER ResourceGroupName
    Resource group for the lab. Created if it does not exist.

.PARAMETER Location
    Azure region.

.PARAMETER Prefix
    Short prefix for resource names, 3 to 8 lowercase letters or digits.

.PARAMETER AlertEmail
    Email address that receives the alerts. Azure sends a confirmation email first.

.PARAMETER Message
    Text written to the blob the web app reads.

.PARAMETER DeployerObjectId
    Object ID that gets Storage Blob Data Contributor to upload the blob. Defaults to
    the signed-in user or service principal.

.PARAMETER Tag
    Optional tags for every resource.

.PARAMETER DeploymentName
    Name of the deployment. test.ps1 reads its outputs.

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab07 -Location westeurope -Prefix lab07 -AlertEmail you@example.com

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources, Az.Websites and Az.Storage, and Owner or User Access
    Administrator on the resource group (for the role assignments).
    Cost: the B1 App Service plan by the hour, plus small amounts for log ingestion
    and availability tests.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [Parameter(Mandatory)]
    [ValidatePattern('^[^@\s]+@[^@\s]+\.[^@\s]+$')]
    [string] $AlertEmail,

    [ValidateNotNullOrEmpty()]
    [string] $Message = 'Hello from a web app with no secrets.',

    [string] $DeployerObjectId,

    [hashtable] $Tag = @{},

    [string] $DeploymentName = 'lab07-monitoring'
)

$ErrorActionPreference = 'Stop'

$context = Get-AzContext
if (-not $context) {
    throw 'Not signed in. Run Connect-AzAccount and select the subscription for the lab.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}

# Work out who is deploying, so they can be given rights to upload the test blob.
$principalType = if ($context.Account.Type -eq 'ServicePrincipal') { 'ServicePrincipal' } else { 'User' }
if (-not $DeployerObjectId) {
    $DeployerObjectId = if ($principalType -eq 'ServicePrincipal') {
        (Get-AzADServicePrincipal -ApplicationId $context.Account.Id).Id
    }
    else {
        (Get-AzADUser -SignedIn).Id
    }
    if (-not $DeployerObjectId) {
        throw 'Could not look up your object ID. Pass it with -DeployerObjectId.'
    }
}

if (-not (Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue)) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, "Create resource group in $Location")) {
        New-AzResourceGroup -Name $ResourceGroupName -Location $Location -Tag $Tag | Out-Null
    }
}

if (-not $PSCmdlet.ShouldProcess($ResourceGroupName, 'Deploy Lab 07')) { return }

Write-Host 'Deploying infrastructure...'
$deployment = New-AzResourceGroupDeployment `
    -Name $DeploymentName `
    -ResourceGroupName $ResourceGroupName `
    -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
    -TemplateParameterObject @{
    prefix                = $Prefix
    location              = $Location
    deployerObjectId      = $DeployerObjectId
    deployerPrincipalType = $principalType
    alertEmail            = $AlertEmail
    tags                  = $Tag
}
if ($deployment.ProvisioningState -ne 'Succeeded') {
    throw "Deployment finished with state $($deployment.ProvisioningState)."
}
$o = $deployment.Outputs

Write-Host 'Uploading the app code (App Service installs the Python packages)...'
$zip = Join-Path ([System.IO.Path]::GetTempPath()) "lab07-app-$([guid]::NewGuid()).zip"
Compress-Archive -Path (Join-Path $PSScriptRoot 'app/*') -DestinationPath $zip -Force
try {
    Publish-AzWebApp -ResourceGroupName $ResourceGroupName -Name $o.webAppName.Value -ArchivePath $zip -Force | Out-Null
}
finally {
    Remove-Item $zip -ErrorAction SilentlyContinue
}

Write-Host 'Uploading the test blob with your Entra ID sign-in...'
$storageContext = New-AzStorageContext -StorageAccountName $o.storageAccountName.Value -UseConnectedAccount
$file = Join-Path ([System.IO.Path]::GetTempPath()) "lab07-$([guid]::NewGuid()).txt"
Set-Content -Path $file -Value $Message -NoNewline
try {
    # New role assignments take a minute or two to reach the storage data plane.
    for ($attempt = 1; $attempt -le 12; $attempt++) {
        try {
            Set-AzStorageBlobContent -Context $storageContext -Container $o.containerName.Value `
                -Blob $o.blobName.Value -File $file -Force | Out-Null
            break
        }
        catch {
            if ($attempt -eq 12) { throw }
            Write-Host "  role assignment not active yet, retrying in 15 seconds ($attempt/12)"
            Start-Sleep -Seconds 15
        }
    }
}
finally {
    Remove-Item $file -ErrorAction SilentlyContinue
}

Write-Host "`nDeployed: $($o.webAppUrl.Value)" -ForegroundColor Green
Write-Host "Next: ./test.ps1 -ResourceGroupName $ResourceGroupName"
