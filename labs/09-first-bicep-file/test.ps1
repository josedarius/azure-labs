<#
.SYNOPSIS
    Proves the deployment is repeatable, and optionally shows what drift looks like.

.DESCRIPTION
    1. Checks the storage account has the settings the template asked for.
    2. Runs what-if again with the same inputs. A repeatable deployment shows no
       creates or deletes the second time.
    3. With -SimulateDrift, changes the minimum TLS version by hand, the way someone
       might in the portal, and shows how what-if reports it. Run deploy.ps1 again to
       put it back.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.PARAMETER Prefix
    Prefix used by deploy.ps1.

.PARAMETER Environment
    Environment used by deploy.ps1.

.PARAMETER Owner
    Owner used by deploy.ps1.

.PARAMETER SimulateDrift
    Change a setting outside of Bicep before the what-if.

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab09 -Prefix lab09 -Owner you@example.com

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab09 -Prefix lab09 -Owner you@example.com -SimulateDrift

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Az.Storage.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [ValidateSet('dev', 'test', 'prod')]
    [string] $Environment = 'dev',

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Owner,

    [switch] $SimulateDrift
)

$ErrorActionPreference = 'Stop'

$name = (Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name "lab09-$Environment").Outputs.storageAccountName.Value
$account = Get-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $name

$checks = @(
    [pscustomobject]@{ Check = 'HTTPS only'; Actual = $account.EnableHttpsTrafficOnly; Pass = $account.EnableHttpsTrafficOnly -eq $true }
    [pscustomobject]@{ Check = 'Minimum TLS 1.2'; Actual = $account.MinimumTlsVersion; Pass = $account.MinimumTlsVersion -eq 'TLS1_2' }
    [pscustomobject]@{ Check = 'No anonymous blob access'; Actual = $account.AllowBlobPublicAccess; Pass = $account.AllowBlobPublicAccess -eq $false }
    [pscustomobject]@{ Check = 'Shared keys off'; Actual = $account.AllowSharedKeyAccess; Pass = $account.AllowSharedKeyAccess -eq $false }
    [pscustomobject]@{ Check = 'Environment tag'; Actual = $account.Tags['Environment']; Pass = $account.Tags['Environment'] -eq $Environment }
)
$checks | Format-Table -AutoSize

if ($SimulateDrift) {
    Write-Host "Simulating drift: setting minimum TLS on $name to 1.0 outside of Bicep..." -ForegroundColor Yellow
    Set-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $name -MinimumTlsVersion TLS1_0 | Out-Null
}

$variables = @{ LAB_PREFIX = $Prefix; LAB_ENVIRONMENT = $Environment; LAB_OWNER = $Owner }
$previous = @{}
foreach ($v in $variables.Keys) {
    $previous[$v] = [Environment]::GetEnvironmentVariable($v)
    [Environment]::SetEnvironmentVariable($v, $variables[$v])
}
try {
    $whatIf = Get-AzResourceGroupDeploymentWhatIfResult `
        -ResourceGroupName $ResourceGroupName `
        -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
        -TemplateParameterFile (Join-Path $PSScriptRoot 'main.bicepparam')
}
finally {
    foreach ($v in $variables.Keys) { [Environment]::SetEnvironmentVariable($v, $previous[$v]) }
}

$summary = $whatIf.Changes | Group-Object ChangeType | Select-Object @{ n = 'Change'; e = { $_.Name } }, Count
$summary | Format-Table -AutoSize

$creates = @($whatIf.Changes | Where-Object ChangeType -in 'Create', 'Delete').Count
$modifies = @($whatIf.Changes | Where-Object ChangeType -eq 'Modify')

if ($checks.Pass -contains $false) {
    Write-Host 'FAIL: the storage account does not have the settings from the template.' -ForegroundColor Red
}
elseif ($creates -gt 0) {
    Write-Host 'FAIL: a second deployment would create or delete resources. The template is not repeatable.' -ForegroundColor Red
}
elseif ($modifies.Count -gt 0) {
    Write-Host 'Drift found. what-if shows what a redeploy would change back:' -ForegroundColor Yellow
    $whatIf | Out-Host
    Write-Host 'Run deploy.ps1 again to put the template back in charge.'
}
else {
    Write-Host 'PASS: settings match the template, and deploying again changes nothing.' -ForegroundColor Green
}
