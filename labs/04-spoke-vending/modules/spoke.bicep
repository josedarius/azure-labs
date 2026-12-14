// The spoke a team gets from the vending process.
//
// One call creates a virtual network with the team's subnets, a baseline network
// security group on every subnet, an optional route table to the hub firewall,
// optional custom DNS, the spoke-side peering, and Contributor for the team's group.
//
// Author: Darius James · https://cloudwithdarius.de

@description('Workload or team name, used in resource names. Lowercase letters, digits and hyphens.')
param workload string

@description('Environment, for example prod or nonprod.')
param environment string

param location string

@description('Address space for the spoke. Must not overlap any other network.')
param addressPrefix string

@description('Subnets as objects with name and addressPrefix.')
param subnets array

@description('Resource ID of the hub virtual network.')
param hubVnetId string

@description('Custom DNS servers for the spoke, for example the hub resolver. Empty keeps Azure DNS.')
param dnsServers array = []

@description('Private IP of the hub firewall. When set, every subnet gets a default route to it.')
param firewallPrivateIp string = ''

@description('Object ID of the Entra ID group that should get Contributor on the spoke. Empty skips it.')
param teamGroupObjectId string = ''

param tags object = {}

var baseName = '${workload}-${environment}'
var useFirewall = !empty(firewallPrivateIp)
var contributorRoleId = 'b24988ac-6181-4c3f-8c10-5c6c8a75bd4c'

resource nsgs 'Microsoft.Network/networkSecurityGroups@2024-05-01' = [for s in subnets: {
  name: 'nsg-${baseName}-${s.name}'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        // Azure already denies inbound internet traffic by default. Saying it explicitly
        // makes the intent visible and keeps it in place if someone adds broad allow rules later.
        name: 'deny-internet-inbound'
        properties: {
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: 'Internet'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}]

resource routeTable 'Microsoft.Network/routeTables@2024-05-01' = if (useFirewall) {
  name: 'rt-${baseName}'
  location: location
  tags: tags
  properties: {
    disableBgpRoutePropagation: true
    routes: [
      {
        name: 'default-to-firewall'
        properties: {
          addressPrefix: '0.0.0.0/0'
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewallPrivateIp
        }
      }
    ]
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-${baseName}'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        addressPrefix
      ]
    }
    dhcpOptions: empty(dnsServers) ? null : {
      dnsServers: dnsServers
    }
    subnets: [for (s, i) in subnets: {
      name: s.name
      properties: {
        addressPrefix: s.addressPrefix
        networkSecurityGroup: {
          id: nsgs[i].id
        }
        routeTable: useFirewall ? {
          id: routeTable.id
        } : null
      }
    }]
  }
}

resource toHub 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: vnet
  name: 'peer-to-${last(split(hubVnetId, '/'))}'
  properties: {
    remoteVirtualNetwork: {
      id: hubVnetId
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    useRemoteGateways: false
  }
}

resource teamContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(teamGroupObjectId)) {
  name: guid(resourceGroup().id, teamGroupObjectId, contributorRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', contributorRoleId)
    principalId: teamGroupObjectId
    principalType: 'Group'
  }
}

output vnetId string = vnet.id
output vnetName string = vnet.name
