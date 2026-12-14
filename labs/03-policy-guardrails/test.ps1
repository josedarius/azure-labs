<#
.SYNOPSIS
    Tries to break each guardrail, then creates one compliant storage account.

.DESCRIPTION
    Attempts four storage account creations in the lab's resource group:

      1. In a region that is not allowed            -> should be denied
      2. Without the required tag                   -> should be denied
      3. With HTTPS-only switched off               -> should be denied
      4. Compliant: allowed region, tag, HTTPS only -> should succeed, then is deleted

    A denial by Azure Policy fails with the error code RequestDisallowedByPolicy,
    which is what the script looks for.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.PARAMETER DisallowedLocation
    A region outside the allowed list. If omitted, the first available region that
    is not allowed is picked automatically.

.PARAMETER TagValue
    Value used for the required tag in the compliant test. Defaults to your account name.

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab03

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Az.Storage.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [string] $DeploymentName = 'lab03-policy',

    [string] $DisallowedLocation,

    [string] $TagValue
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName).Outputs
$tagName = $outputs.requiredTagName.Value
$allowed = @($outputs.allowedLocations.Value | ForEach-Object { $_.ToString() })

if (-not $TagValue) { $TagValue = (Get-AzContext).Account.Id }
if (-not $DisallowedLocation) {
    $DisallowedLocation = (Get-AzLocation |
            Where-Object { $_.RegionType -eq 'Physical' -and $allowed -notcontains $_.Location } |
            Select-Object -First 1).Location
}

function Get-TestAccountName {
    'stlab03' + -join ((97..122) + (48..57) | Get-Random -Count 10 | ForEach-Object { [char]$_ })
}

function Test-StorageCreation {
    param([string] $Check, [bool] $ExpectDenied, [hashtable] $Params)

    $name = Get-TestAccountName
    $base = @{
        ResourceGroupName = $ResourceGroupName
        Name              = $name
        SkuName           = 'Standard_LRS'
        Kind              = 'StorageV2'
    }
    try {
        New-AzStorageAccount @base @Params | Out-Null
        $outcome = 'created'
        Remove-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $name -Force
    }
    catch {
        $outcome = if ("$_" -match 'RequestDisallowedByPolicy') { 'denied by policy' } else { "error: $($_.Exception.Message)" }
    }

    [pscustomobject]@{
        Check    = $Check
        Expected = if ($ExpectDenied) { 'denied by policy' } else { 'created' }
        Actual   = $outcome
        Pass     = if ($ExpectDenied) { $outcome -eq 'denied by policy' } else { $outcome -eq 'created' }
    }
}

$tags = @{ $tagName = $TagValue }
$results = @(
    Test-StorageCreation -Check "Region $DisallowedLocation" -ExpectDenied $true -Params @{ Location = $DisallowedLocation; Tag = $tags }
    Test-StorageCreation -Check "No $tagName tag" -ExpectDenied $true -Params @{ Location = $allowed[0] }
    Test-StorageCreation -Check 'HTTPS only switched off' -ExpectDenied $true -Params @{ Location = $allowed[0]; Tag = $tags; EnableHttpsTrafficOnly = $false }
    Test-StorageCreation -Check 'Compliant account' -ExpectDenied $false -Params @{ Location = $allowed[0]; Tag = $tags; EnableHttpsTrafficOnly = $true }
)
$results | Format-Table -AutoSize

if ($results.Pass -contains $false) {
    Write-Host 'Some checks failed. If the policies were assigned in the last 30 minutes, wait and run the test again.' -ForegroundColor Yellow
}
else {
    Write-Host 'PASS: every guardrail denied what it should, and the compliant account was allowed.' -ForegroundColor Green
}
