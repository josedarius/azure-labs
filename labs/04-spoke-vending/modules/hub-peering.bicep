// Hub-side peering to a spoke. Deployed into the hub's resource group, which is why
// it is a separate module: a deployment can only create resources in its own scope.
//
// Author: Darius James · https://cloudwithdarius.de

param hubVnetName string
param spokeVnetId string
param spokeVnetName string

resource hub 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: hubVnetName
}

resource peering 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: hub
  name: 'peer-to-${spokeVnetName}'
  properties: {
    remoteVirtualNetwork: {
      id: spokeVnetId
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: false
  }
}
