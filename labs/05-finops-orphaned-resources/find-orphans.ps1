<#
.SYNOPSIS
    Finds the orphaned resources in the lab's resource group and checks the result.

.DESCRIPTION
    Runs the same Resource Graph queries as Get-OrphanedResource.ps1 in azure-toolkit,
    limited to one resource group, then compares what it found with what the lab
    deployed on purpose. Every orphan should be found, and nothing in use should be.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.EXAMPLE
    ./find-orphans.ps1 -ResourceGroupName rg-lab05

.NOTES
    Author: Darius James
    Needs Az.ResourceGraph and Az.Resources.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[-\w\._\(\)]{1,90}$')]
    [string] $ResourceGroupName,

    [string] $DeploymentName = 'lab05-orphans'
)

$ErrorActionPreference = 'Stop'

$subscriptionId = (Get-AzContext).Subscription.Id
$outputs = (Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName).Outputs
$expected = @($outputs.expectedOrphans.Value | ForEach-Object { $_.ToString() })
$inUse = @($outputs.inUse.Value | ForEach-Object { $_.ToString() })

$query = @"
resources
| where subscriptionId == '$subscriptionId' and resourceGroup =~ '$ResourceGroupName'
| where (type =~ 'microsoft.compute/disks' and tostring(properties.diskState) =~ 'Unattached')
     or (type =~ 'microsoft.network/publicipaddresses' and isnull(properties.ipConfiguration) and isnull(properties.natGateway))
     or (type =~ 'microsoft.network/networkinterfaces' and isnull(properties.virtualMachine) and isnull(properties.privateEndpoint))
     or (type =~ 'microsoft.network/networksecuritygroups' and isnull(properties.networkInterfaces) and isnull(properties.subnets))
| project name, type, id
"@

$response = Search-AzGraph -Query $query -Subscription $subscriptionId -First 1000
$found = if ($null -ne $response.Data) { @($response.Data) } else { @($response) }
$foundNames = @($found | ForEach-Object { $_.name })

$found | Select-Object name, type | Format-Table -AutoSize

$missed = @($expected | Where-Object { $foundNames -notcontains $_ })
$wrong = @($inUse | Where-Object { $foundNames -contains $_ })

if ($missed.Count -eq 0 -and $wrong.Count -eq 0) {
    Write-Host "PASS: found all $($expected.Count) orphans, and nothing that is in use." -ForegroundColor Green
}
else {
    if ($missed) { Write-Host "Not found yet: $($missed -join ', '). Resource Graph may still be catching up; try again in a minute." -ForegroundColor Yellow }
    if ($wrong) { Write-Host "Flagged but in use: $($wrong -join ', ')." -ForegroundColor Red }
}
