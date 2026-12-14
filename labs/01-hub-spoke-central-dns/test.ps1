<#
.SYNOPSIS
    Checks that the storage account resolves privately inside the spoke and publicly outside it.

.DESCRIPTION
    Reads the deployment outputs, then resolves the blob host name twice:
      1. from the test VM in the spoke, through Invoke-AzVMRunCommand (no SSH or public IP needed)
      2. from the machine you run this script on

    Inside the spoke the answer should be the Private Endpoint's IP. Outside Azure it
    should be a public IP, because your machine cannot see the privatelink zone. That
    difference is the whole point of the lab.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab01

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Az.Compute. The run command takes a minute or two.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [string] $DeploymentName = 'lab01-hub-spoke'
)

$ErrorActionPreference = 'Stop'
$privateRange = '^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.)'

$deployment = Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName
$blobHost = $deployment.Outputs.blobHostName.Value
$vmName = $deployment.Outputs.vmName.Value

Write-Host "Resolving $blobHost from $vmName (inside the spoke)..."
$run = Invoke-AzVMRunCommand -ResourceGroupName $ResourceGroupName -VMName $vmName `
    -CommandId 'RunShellScript' -ScriptString "getent hosts $blobHost || true"
$message = ($run.Value | Select-Object -First 1).Message
$insideIp = [regex]::Match($message, '(\d{1,3}\.){3}\d{1,3}').Value

Write-Host "Resolving $blobHost from this machine (outside Azure)..."
try {
    $outsideIp = ([System.Net.Dns]::GetHostAddresses($blobHost) |
            Where-Object AddressFamily -eq 'InterNetwork' | Select-Object -First 1).IPAddressToString
}
catch {
    $outsideIp = $null
}

$insideOk = $insideIp -match $privateRange
$outsideOk = $outsideIp -and ($outsideIp -notmatch $privateRange)

[pscustomobject]@{
    HostName      = $blobHost
    InsideSpoke   = if ($insideIp) { $insideIp } else { 'no answer' }
    OutsideAzure  = if ($outsideIp) { $outsideIp } else { 'no answer' }
    PrivateInside = $insideOk
    PublicOutside = [bool]$outsideOk
}

if ($insideOk) {
    Write-Host "`nPASS: the spoke resolves the storage account to its Private Endpoint." -ForegroundColor Green
}
else {
    Write-Host "`nFAIL: the spoke did not get a private IP. Check the spoke's DNS servers and the zone link on the hub." -ForegroundColor Red
}
