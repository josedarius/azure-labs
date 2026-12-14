<#
.SYNOPSIS
    Checks that the web app reads the blob with its managed identity, and that no secret exists.

.DESCRIPTION
    Three checks:
      1. The web app returns the blob content.
      2. None of the web app's settings contains a storage key or connection string.
      3. The storage account rejects key-based access, so a leaked key would be useless.

    The first request after a deployment can take a while, because App Service is
    still building and starting the app. The script retries for a few minutes.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab06

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources, Az.Websites and Az.Storage.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [string] $DeploymentName = 'lab06-web-app'
)

$ErrorActionPreference = 'Stop'

$o = (Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName).Outputs
$url = $o.webAppUrl.Value

# 1. The app reads the blob
Write-Host "Calling $url ..."
$response = $null
for ($attempt = 1; $attempt -le 20; $attempt++) {
    try {
        $response = Invoke-RestMethod -Uri $url -TimeoutSec 60 -SkipHttpErrorCheck -StatusCodeVariable status
        if ($status -eq 200) { break }
    }
    catch {
        $status = 0
    }
    Start-Sleep -Seconds 15
}
$readsBlob = $status -eq 200 -and $response.status -eq 'ok'

# 2. No secrets in the app settings
$app = Get-AzWebApp -ResourceGroupName $ResourceGroupName -Name $o.webAppName.Value
$secretLike = @($app.SiteConfig.AppSettings | Where-Object { $_.Value -match 'AccountKey=|SharedAccessSignature=|sig=' })

# 3. Keys are useless
$keyRejected = $false
try {
    $key = (Get-AzStorageAccountKey -ResourceGroupName $ResourceGroupName -Name $o.storageAccountName.Value)[0].Value
    $keyContext = New-AzStorageContext -StorageAccountName $o.storageAccountName.Value -StorageAccountKey $key
    Get-AzStorageBlob -Context $keyContext -Container $o.containerName.Value -ErrorAction Stop | Out-Null
}
catch {
    $keyRejected = "$_" -match 'KeyBasedAuthenticationNotPermitted|not permitted|403'
}

$results = @(
    [pscustomobject]@{ Check = 'Web app reads the blob'; Result = if ($readsBlob) { $response.content } else { "HTTP $status" }; Pass = $readsBlob }
    [pscustomobject]@{ Check = 'No keys in app settings'; Result = "$($secretLike.Count) found"; Pass = $secretLike.Count -eq 0 }
    [pscustomobject]@{ Check = 'Account key rejected'; Result = if ($keyRejected) { 'rejected' } else { 'accepted' }; Pass = $keyRejected }
)
$results | Format-Table -AutoSize

if ($results.Pass -contains $false) {
    Write-Host 'At least one check failed. If you just deployed, wait a minute and run the test again.' -ForegroundColor Yellow
}
else {
    Write-Host 'PASS: the app reads storage with its managed identity, and there is no secret to leak.' -ForegroundColor Green
}
