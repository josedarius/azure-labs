// Lab 04: spoke vending
//
// Reads a list of spoke requests and gives each team a ready-to-use spoke: its own
// resource group, a peered virtual network with governed subnets, tags, and access
// for the team's group. The hub is created too, so the lab stands on its own.
//
// Deployed at subscription scope, because it creates resource groups.
//
// Author: Darius James · https://cloudwithdarius.de

targetScope = 'subscription'

metadata name = 'Lab 04: spoke vending'
metadata author = 'Darius James'

@description('Region for every resource group and network.')
param location string

@description('Short prefix for the hub resource names.')
@minLength(3)
@maxLength(8)
param prefix string

@description('Address space of the hub virtual network.')
param hubAddressPrefix string

@description('''Spoke requests. Each item:
{
  workload: 'orders', environment: 'prod', owner: 'team-orders@example.com',
  addressPrefix: '10.40.0.0/24',
  subnets: [ { name: 'app', addressPrefix: '10.40.0.0/26' } ],
  teamGroupObjectId: '' // optional
}''')
param spokes array

@description('Custom DNS servers for every spoke. Empty keeps Azure DNS.')
param dnsServers array = []

@description('Private IP of a hub firewall. Empty means no forced routing.')
param firewallPrivateIp string = ''

@description('Tags for every resource group, merged with each spoke\'s own tags.')
param tags object = {}

var hubResourceGroupName = 'rg-${prefix}-hub'

resource hubRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: hubResourceGroupName
  location: location
  tags: tags
}

module hub 'modules/hub.bicep' = {
  scope: hubRg
  name: 'hub'
  params: {
    name: 'vnet-${prefix}-hub'
    location: location
    addressPrefix: hubAddressPrefix
    tags: tags
  }
}

resource spokeRgs 'Microsoft.Resources/resourceGroups@2024-03-01' = [for s in spokes: {
  name: 'rg-${s.workload}-${s.environment}-network'
  location: location
  tags: union(tags, {
    Workload: s.workload
    Environment: s.environment
    Owner: s.owner
  })
}]

module spokeNetworks 'modules/spoke.bicep' = [for (s, i) in spokes: {
  scope: spokeRgs[i]
  name: 'spoke-${s.workload}-${s.environment}'
  params: {
    workload: s.workload
    environment: s.environment
    location: location
    addressPrefix: s.addressPrefix
    subnets: s.subnets
    hubVnetId: hub.outputs.id
    dnsServers: dnsServers
    firewallPrivateIp: firewallPrivateIp
    teamGroupObjectId: s.?teamGroupObjectId ?? ''
    tags: union(tags, {
      Workload: s.workload
      Environment: s.environment
      Owner: s.owner
    })
  }
}]

// One at a time: parallel peering changes on the same hub VNet conflict with each other.
@batchSize(1)
module hubPeerings 'modules/hub-peering.bicep' = [for (s, i) in spokes: {
  scope: hubRg
  name: 'hub-peering-${s.workload}-${s.environment}'
  params: {
    hubVnetName: hub.outputs.name
    spokeVnetId: spokeNetworks[i].outputs.vnetId
    spokeVnetName: spokeNetworks[i].outputs.vnetName
  }
}]

output hubResourceGroupName string = hubRg.name
output hubVnetName string = hub.outputs.name
output spokeResourceGroups array = [for (s, i) in spokes: spokeRgs[i].name]
output spokeVnetNames array = [for (s, i) in spokes: spokeNetworks[i].outputs.vnetName]
