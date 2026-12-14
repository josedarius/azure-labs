<#
.SYNOPSIS
    Deploys Lab 04: vends one spoke per request in a JSON file.

.DESCRIPTION
    Reads the spoke requests, checks that no requested range overlaps another or the
    hub, and deploys main.bicep at subscription scope. Each request becomes its own
    resource group with a peered virtual network, governed subnets and tags.

    Start from spokes.example.json: copy it, change the workloads, owners and ranges,
    and pass your copy with -SpokesFile.

.PARAMETER Location
    Region for all resource groups and networks.

.PARAMETER Prefix
    Short prefix for the hub resources, 3 to 8 lowercase letters or digits.

.PARAMETER SpokesFile
    Path to the JSON file with the spoke requests.

.PARAMETER HubAddressPrefix
    Address space for the hub virtual network.

.PARAMETER DnsServer
    Optional custom DNS servers for every spoke, for example a hub resolver IP.

.PARAMETER FirewallPrivateIp
    Optional private IP of a hub firewall. When set, every spoke subnet routes to it.

.PARAMETER Tag
    Tags for every resource group, on top of the Workload, Environment and Owner tags.

.PARAMETER DeploymentName
    Name of the subscription deployment. test.ps1 and cleanup.ps1 read its outputs.

.EXAMPLE
    ./deploy.ps1 -Location westeurope -Prefix lab04 -SpokesFile ./spokes.example.json

.NOTES
    Author: Darius James
    Needs Contributor on the subscription, plus User Access Administrator or Owner if any
    request sets teamGroupObjectId. Practically free: VNets, NSGs and peerings cost nothing
    until traffic flows.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -Path $_ -PathType Leaf })]
    [string] $SpokesFile,

    [ValidatePattern('^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$')]
    [string] $HubAddressPrefix = '10.0.0.0/22',

    [string[]] $DnsServer = @(),

    [string] $FirewallPrivateIp = '',

    [hashtable] $Tag = @{},

    [string] $DeploymentName = 'lab04-spoke-vending'
)

$ErrorActionPreference = 'Stop'

function ConvertTo-IPv4Range {
    param([string] $Cidr)
    $address, $bits = $Cidr.Split('/')
    $bytes = ([System.Net.IPAddress]::Parse($address)).GetAddressBytes()
    [uint64]$value = ([uint64]$bytes[0] -shl 24) + ([uint64]$bytes[1] -shl 16) + ([uint64]$bytes[2] -shl 8) + [uint64]$bytes[3]
    [uint64]$size = [math]::Pow(2, 32 - [int]$bits)
    [uint64]$start = [math]::Floor($value / $size) * $size
    [pscustomobject]@{ Cidr = $Cidr; Start = $start; End = $start + $size - 1 }
}

if (-not (Get-AzContext)) {
    throw 'Not signed in. Run Connect-AzAccount and select the subscription for the lab.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}

$spokes = @(Get-Content -Path $SpokesFile -Raw | ConvertFrom-Json -AsHashtable)
if ($spokes.Count -eq 0) { throw "No spoke requests found in $SpokesFile." }

# Validate the request before anything is deployed: required fields, and no overlaps
# between spokes, or between a spoke and the hub.
$required = 'workload', 'environment', 'owner', 'addressPrefix', 'subnets'
foreach ($s in $spokes) {
    $missing = $required | Where-Object { -not $s.ContainsKey($_) -or -not $s[$_] }
    if ($missing) { throw "A spoke request is missing: $($missing -join ', ')." }
}

$ranges = @(ConvertTo-IPv4Range $HubAddressPrefix) + @($spokes | ForEach-Object { ConvertTo-IPv4Range $_.addressPrefix })
for ($i = 0; $i -lt $ranges.Count; $i++) {
    for ($j = $i + 1; $j -lt $ranges.Count; $j++) {
        if ($ranges[$i].Start -le $ranges[$j].End -and $ranges[$j].Start -le $ranges[$i].End) {
            throw "Address ranges overlap: $($ranges[$i].Cidr) and $($ranges[$j].Cidr). Fix the request and try again."
        }
    }
}
Write-Host "Request OK: $($spokes.Count) spoke(s), no overlapping ranges."

$parameters = @{
    location          = $Location
    prefix            = $Prefix
    hubAddressPrefix  = $HubAddressPrefix
    spokes            = $spokes
    dnsServers        = $DnsServer
    firewallPrivateIp = $FirewallPrivateIp
    tags              = $Tag
}

if ($PSCmdlet.ShouldProcess((Get-AzContext).Subscription.Name, "Vend $($spokes.Count) spoke(s)")) {
    $deployment = New-AzSubscriptionDeployment `
        -Name $DeploymentName `
        -Location $Location `
        -TemplateFile (Join-Path $PSScriptRoot 'main.bicep') `
        -TemplateParameterObject $parameters

    if ($deployment.ProvisioningState -ne 'Succeeded') {
        throw "Deployment finished with state $($deployment.ProvisioningState)."
    }

    $deployment.Outputs.spokeVnetNames.Value | ForEach-Object { $_.ToString() } |
        ForEach-Object { Write-Host "  vended $_" -ForegroundColor Green }
    Write-Host "`nNext: ./test.ps1"
}
