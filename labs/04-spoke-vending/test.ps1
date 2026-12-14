<#
.SYNOPSIS
    Checks that every vended spoke is wired in and governed the way the request asked.

.DESCRIPTION
    For each spoke from the deployment outputs, checks that:
      - the peering is Connected on both the spoke and the hub side
      - every subnet has a network security group
      - the resource group carries the Workload, Environment and Owner tags

.PARAMETER DeploymentName
    Name of the subscription deployment used by deploy.ps1.

.EXAMPLE
    ./test.ps1

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Az.Network.
#>
[CmdletBinding()]
param(
    [string] $DeploymentName = 'lab04-spoke-vending'
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzSubscriptionDeployment -Name $DeploymentName).Outputs
$hubRg = $outputs.hubResourceGroupName.Value
$hubName = $outputs.hubVnetName.Value
$spokeRgs = @($outputs.spokeResourceGroups.Value | ForEach-Object { $_.ToString() })
$spokeNames = @($outputs.spokeVnetNames.Value | ForEach-Object { $_.ToString() })

$hubPeerings = Get-AzVirtualNetworkPeering -ResourceGroupName $hubRg -VirtualNetworkName $hubName

$results = for ($i = 0; $i -lt $spokeNames.Count; $i++) {
    $vnet = Get-AzVirtualNetwork -ResourceGroupName $spokeRgs[$i] -Name $spokeNames[$i]
    $rg = Get-AzResourceGroup -Name $spokeRgs[$i]

    $spokeSide = ($vnet.VirtualNetworkPeerings | Select-Object -First 1).PeeringState
    $hubSide = ($hubPeerings | Where-Object { $_.RemoteVirtualNetwork.Id -eq $vnet.Id }).PeeringState
    $subnetsWithoutNsg = @($vnet.Subnets | Where-Object { -not $_.NetworkSecurityGroup }).Name
    $missingTags = @('Workload', 'Environment', 'Owner' | Where-Object { -not $rg.Tags -or -not $rg.Tags[$_] })

    [pscustomobject]@{
        Spoke       = $spokeNames[$i]
        SpokeSide   = $spokeSide
        HubSide     = $hubSide
        NsgMissing  = $subnetsWithoutNsg -join ', '
        TagsMissing = $missingTags -join ', '
        Pass        = $spokeSide -eq 'Connected' -and $hubSide -eq 'Connected' -and
                      $subnetsWithoutNsg.Count -eq 0 -and $missingTags.Count -eq 0
    }
}
$results | Format-Table -AutoSize

if ($results.Pass -contains $false) {
    Write-Host 'At least one spoke is not wired in or governed as expected.' -ForegroundColor Red
}
else {
    Write-Host "PASS: $($results.Count) spoke(s) peered, protected and tagged." -ForegroundColor Green
}
