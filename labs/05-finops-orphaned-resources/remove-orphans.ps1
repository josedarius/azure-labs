<#
.SYNOPSIS
    Deletes the orphaned resources in the lab's resource group, one confirmation at a time.

.DESCRIPTION
    Finds the orphans with the same queries as find-orphans.ps1 and removes each one,
    asking for confirmation first. Run it with -WhatIf before anything else: in a real
    estate, an orphaned disk is sometimes the only copy of something someone needs.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.EXAMPLE
    ./remove-orphans.ps1 -ResourceGroupName rg-lab05 -WhatIf

.EXAMPLE
    ./remove-orphans.ps1 -ResourceGroupName rg-lab05

.NOTES
    Author: Darius James
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[-\w\._\(\)]{1,90}$')]
    [string] $ResourceGroupName
)

$ErrorActionPreference = 'Stop'

$subscriptionId = (Get-AzContext).Subscription.Id
$query = @"
resources
| where subscriptionId == '$subscriptionId' and resourceGroup =~ '$ResourceGroupName'
| where (type =~ 'microsoft.compute/disks' and tostring(properties.diskState) =~ 'Unattached')
     or (type =~ 'microsoft.network/publicipaddresses' and isnull(properties.ipConfiguration) and isnull(properties.natGateway))
     or (type =~ 'microsoft.network/networkinterfaces' and isnull(properties.virtualMachine) and isnull(properties.privateEndpoint))
     or (type =~ 'microsoft.network/networksecuritygroups' and isnull(properties.networkInterfaces) and isnull(properties.subnets))
| project name, type, id
"@

# NICs first: a NIC can hold an NSG or public IP, which cannot be deleted while it is attached.
$order = @{ 'microsoft.network/networkinterfaces' = 0 }
$response = Search-AzGraph -Query $query -Subscription $subscriptionId -First 1000
$rows = if ($null -ne $response.Data) { @($response.Data) } else { @($response) }
$orphans = @($rows |
        Sort-Object { if ($order.ContainsKey($_.type.ToLower())) { $order[$_.type.ToLower()] } else { 1 } })

if ($orphans.Count -eq 0) {
    Write-Host 'No orphaned resources found.'
    return
}

foreach ($o in $orphans) {
    if ($PSCmdlet.ShouldProcess("$($o.name) ($($o.type))", 'Delete')) {
        Remove-AzResource -ResourceId $o.id -Force | Out-Null
        Write-Host "Deleted $($o.name)" -ForegroundColor Green
    }
}
