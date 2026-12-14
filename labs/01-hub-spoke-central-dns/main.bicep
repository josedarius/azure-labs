// Lab 01: hub-spoke network with central DNS
// Author: Darius James · https://cloudwithdarius.de
//
// Builds the smallest version of a design you would run in production:
//   - a hub virtual network with an Azure DNS Private Resolver (inbound endpoint)
//   - a spoke virtual network peered to the hub, using the resolver as its DNS server
//   - a storage account with public access disabled, reachable only through a
//     blob Private Endpoint in the spoke
//   - the privatelink.blob zone, linked to the hub only
//   - a small Linux VM in the spoke (no public IP) to test name resolution from
//
// Everything is a parameter. Address ranges have sensible defaults you can override.

metadata name = 'Lab 01: hub-spoke with central DNS'
metadata author = 'Darius James'

@description('Short prefix for every resource name, for example cwd01. Lowercase letters and digits only.')
@minLength(3)
@maxLength(8)
param prefix string

@description('Region for all resources.')
param location string = resourceGroup().location

@description('Address space of the hub virtual network.')
param hubAddressPrefix string = '10.0.0.0/22'

@description('Subnet for the DNS Private Resolver inbound endpoint. At least /28.')
param resolverInboundSubnetPrefix string = '10.0.0.0/28'

@description('Address space of the spoke virtual network.')
param spokeAddressPrefix string = '10.10.0.0/22'

@description('Workload subnet in the spoke, used by the test VM.')
param workloadSubnetPrefix string = '10.10.0.0/24'

@description('Subnet in the spoke for Private Endpoints.')
param endpointSubnetPrefix string = '10.10.1.0/24'

@description('Admin user name for the test VM.')
param adminUsername string

@description('SSH public key for the test VM. Password login is disabled.')
@secure()
param sshPublicKey string

@description('Size of the test VM.')
param vmSize string = 'Standard_B1s'

@description('Tags applied to every resource.')
param tags object = {}

var names = {
  hubVnet: 'vnet-${prefix}-hub'
  spokeVnet: 'vnet-${prefix}-spoke'
  resolver: 'dnspr-${prefix}-hub'
  storage: take('st${prefix}${uniqueString(resourceGroup().id)}', 24)
  privateEndpoint: 'pe-${prefix}-blob'
  nsg: 'nsg-${prefix}-workload'
  vm: 'vm-${prefix}-test'
  nic: 'nic-${prefix}-test'
}
var blobZoneName = 'privatelink.blob.${environment().suffixes.storage}'

// ---------- Hub ----------

resource hubVnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: names.hubVnet
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        hubAddressPrefix
      ]
    }
    subnets: [
      {
        name: 'snet-dns-inbound'
        properties: {
          addressPrefix: resolverInboundSubnetPrefix
          delegations: [
            {
              name: 'dnsResolvers'
              properties: {
                serviceName: 'Microsoft.Network/dnsResolvers'
              }
            }
          ]
        }
      }
    ]
  }
}

resource resolver 'Microsoft.Network/dnsResolvers@2022-07-01' = {
  name: names.resolver
  location: location
  tags: tags
  properties: {
    virtualNetwork: {
      id: hubVnet.id
    }
  }
}

resource inbound 'Microsoft.Network/dnsResolvers/inboundEndpoints@2022-07-01' = {
  parent: resolver
  name: 'inbound'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        privateIpAllocationMethod: 'Dynamic'
        subnet: {
          id: hubVnet.properties.subnets[0].id
        }
      }
    ]
  }
}

resource blobZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: blobZoneName
  location: 'global'
  tags: tags
}

resource blobZoneHubLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: blobZone
  name: 'link-${names.hubVnet}'
  location: 'global'
  tags: tags
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: hubVnet.id
    }
  }
}

// ---------- Spoke ----------

resource nsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: names.nsg
  location: location
  tags: tags
  properties: {
    securityRules: []
  }
}

resource spokeVnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: names.spokeVnet
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        spokeAddressPrefix
      ]
    }
    // The spoke uses the hub resolver, so it sees every zone linked to the hub.
    dhcpOptions: {
      dnsServers: [
        inbound.properties.ipConfigurations[0].privateIpAddress
      ]
    }
    subnets: [
      {
        name: 'snet-workload'
        properties: {
          addressPrefix: workloadSubnetPrefix
          networkSecurityGroup: {
            id: nsg.id
          }
        }
      }
      {
        name: 'snet-endpoints'
        properties: {
          addressPrefix: endpointSubnetPrefix
        }
      }
    ]
  }
}

resource hubToSpoke 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: hubVnet
  name: 'peer-to-${names.spokeVnet}'
  properties: {
    remoteVirtualNetwork: {
      id: spokeVnet.id
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
}

resource spokeToHub 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = {
  parent: spokeVnet
  name: 'peer-to-${names.hubVnet}'
  properties: {
    remoteVirtualNetwork: {
      id: hubVnet.id
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
}

// ---------- Storage behind a Private Endpoint ----------

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: names.storage
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: {
    name: 'Standard_LRS'
  }
  properties: {
    publicNetworkAccess: 'Disabled'
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
  }
}

resource privateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: names.privateEndpoint
  location: location
  tags: tags
  properties: {
    subnet: {
      id: spokeVnet.properties.subnets[1].id
    }
    privateLinkServiceConnections: [
      {
        name: 'blob'
        properties: {
          privateLinkServiceId: storage.id
          groupIds: [
            'blob'
          ]
        }
      }
    ]
  }
}

resource zoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: privateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'blob'
        properties: {
          privateDnsZoneId: blobZone.id
        }
      }
    ]
  }
}

// ---------- Test VM ----------

resource nic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: names.nic
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: spokeVnet.properties.subnets[0].id
          }
        }
      }
    ]
  }
}

resource vm 'Microsoft.Compute/virtualMachines@2024-07-01' = {
  name: names.vm
  location: location
  tags: tags
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: names.vm
      adminUsername: adminUsername
      linuxConfiguration: {
        disablePasswordAuthentication: true
        ssh: {
          publicKeys: [
            {
              path: '/home/${adminUsername}/.ssh/authorized_keys'
              keyData: sshPublicKey
            }
          ]
        }
      }
    }
    storageProfile: {
      imageReference: {
        publisher: 'Canonical'
        offer: '0001-com-ubuntu-server-jammy'
        sku: '22_04-lts-gen2'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        deleteOption: 'Delete'
        managedDisk: {
          storageAccountType: 'Standard_LRS'
        }
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nic.id
          properties: {
            deleteOption: 'Delete'
          }
        }
      ]
    }
  }
  dependsOn: [
    spokeToHub
    hubToSpoke
  ]
}

output storageAccountName string = storage.name
output blobHostName string = '${storage.name}.blob.${environment().suffixes.storage}'
output resolverInboundIp string = inbound.properties.ipConfigurations[0].privateIpAddress
output vmName string = vm.name
