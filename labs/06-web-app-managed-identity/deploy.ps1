<#
.SYNOPSIS
    Deploys Lab 06: a Python web app that reads storage with its managed identity.

.DESCRIPTION
    1. Deploys main.bicep: storage account with shared keys off, App Service plan,
       web app with a system-assigned identity, and two data-plane role assignments.
    2. Uploads the app code from ./app. App Service builds it on deployment.
    3. Uploads the test blob with your own Entra ID sign-in. No keys are used.

.PARAMETER ResourceGroupName
    Resource group for the lab. Created if it does not exist.

.PARAMETER Location
    Azure region.

.PARAMETER Prefix
    Short prefix for resource names, 3 to 8 lowercase letters or digits.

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
    ./deploy.ps1 -ResourceGroupName rg-lab06 -Location westeurope -Prefix lab06

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources, Az.Websites and Az.Storage, and Owner or User Access
    Administrator on the resource group (for the role assignments).
    Cost: the B1 App Service plan is billed by the hour while it exists.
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

    [ValidateNotNullOrEmpty()]
    [string] $Message = 'Hello from a web app with no secrets.',

    [string] $DeployerObjectId,

    [hashtable] $Tag = @{},

    [string] $DeploymentName = 'lab06-web-app'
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

if (-not $PSCmdlet.ShouldProcess($ResourceGroupName, 'Deploy Lab 06')) { return }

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
    tags                  = $Tag
}
if ($deployment.ProvisioningState -ne 'Succeeded') {
    throw "Deployment finished with state $($deployment.ProvisioningState)."
}
$o = $deployment.Outputs

Write-Host 'Uploading the app code (App Service installs the Python packages)...'
$zip = Join-Path ([System.IO.Path]::GetTempPath()) "lab06-app-$([guid]::NewGuid()).zip"
Compress-Archive -Path (Join-Path $PSScriptRoot 'app/*') -DestinationPath $zip -Force
try {
    Publish-AzWebApp -ResourceGroupName $ResourceGroupName -Name $o.webAppName.Value -ArchivePath $zip -Force | Out-Null
}
finally {
    Remove-Item $zip -ErrorAction SilentlyContinue
}

Write-Host 'Uploading the test blob with your Entra ID sign-in...'
$storageContext = New-AzStorageContext -StorageAccountName $o.storageAccountName.Value -UseConnectedAccount
$file = Join-Path ([System.IO.Path]::GetTempPath()) "lab06-$([guid]::NewGuid()).txt"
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
