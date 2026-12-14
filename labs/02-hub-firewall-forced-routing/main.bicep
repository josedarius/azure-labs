// Lab 02: Azure Firewall in the hub, all spoke traffic forced through it
//
// Builds on lab 01. Two spokes peer with a hub that runs Azure Firewall (Basic tier).
// Route tables on the spoke subnets send everything, including spoke-to-spoke
// traffic, to the firewall. A firewall policy allows a short list of internet
// destinations and SSH between the spokes, and denies everything else.
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Lab 02: hub firewall with forced routing'
metadata author = 'Darius James'

@description('Short prefix for every resource name. Lowercase letters and digits only.')
@minLength(3)
@maxLength(8)
param prefix string

@description('Region for all resources.')
param location string = resourceGroup().location

@description('Address space of the hub virtual network.')
param hubAddressPrefix string = '10.0.0.0/22'

@description('AzureFirewallSubnet. Must be at least /26.')
param firewallSubnetPrefix string = '10.0.0.0/26'

@description('AzureFirewallManagementSubnet, required by the Basic tier. Must be at least /26.')
param firewallManagementSubnetPrefix string = '10.0.0.64/26'

@description('Address spaces of the two spokes.')
param spokeAddressPrefixes array = [
  '10.10.0.0/24'
  '10.20.0.0/24'
]

@description('Internet destinations the spokes may reach over HTTP and HTTPS. Everything else is denied.')
param allowedFqdns array = [
  'api.ipify.org'
  'azure.archive.ubuntu.com'
  'security.ubuntu.com'
]

@description('Admin user name for the test VMs.')
param adminUsername string

@description('SSH public key for the test VMs.')
@secure()
param sshPublicKey string

@description('Size of the test VMs.')
param vmSize string = 'Standard_B1s'

@description('Tags applied to every resource.')
param tags object = {}

var hubName = 'vnet-${prefix}-hub'
var spokeNames = [for (p, i) in spokeAddressPrefixes: 'vnet-${prefix}-spoke${i + 1}']

// ---------- Hub and firewall ----------

resource hubVnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: hubName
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
        name: 'AzureFirewallSubnet'
        properties: {
          addressPrefix: firewallSubnetPrefix
        }
      }
      {
        name: 'AzureFirewallManagementSubnet'
        properties: {
          addressPrefix: firewallManagementSubnetPrefix
        }
      }
    ]
  }
}

resource firewallPip 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-${prefix}-afw'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource firewallMgmtPip 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-${prefix}-afw-mgmt'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource policy 'Microsoft.Network/firewallPolicies@2024-05-01' = {
  name: 'afwp-${prefix}'
  location: location
  tags: tags
  properties: {
    sku: {
      tier: 'Basic'
    }
  }
}

resource rules 'Microsoft.Network/firewallPolicies/ruleCollectionGroups@2024-05-01' = {
  parent: policy
  name: 'lab-rules'
  properties: {
    priority: 200
    ruleCollections: [
      {
        ruleCollectionType: 'FirewallPolicyFilterRuleCollection'
        name: 'allow-spoke-to-spoke'
        priority: 100
        action: {
          type: 'Allow'
        }
        rules: [
          {
            ruleType: 'NetworkRule'
            name: 'ssh-between-spokes'
            ipProtocols: [
              'TCP'
            ]
            sourceAddresses: spokeAddressPrefixes
            destinationAddresses: spokeAddressPrefixes
            destinationPorts: [
              '22'
            ]
          }
          {
            ruleType: 'NetworkRule'
            name: 'icmp-between-spokes'
            ipProtocols: [
              'ICMP'
            ]
            sourceAddresses: spokeAddressPrefixes
            destinationAddresses: spokeAddressPrefixes
            destinationPorts: [
              '*'
            ]
          }
        ]
      }
      {
        ruleCollectionType: 'FirewallPolicyFilterRuleCollection'
        name: 'allow-internet-fqdns'
        priority: 200
        action: {
          type: 'Allow'
        }
        rules: [
          {
            ruleType: 'ApplicationRule'
            name: 'approved-destinations'
            sourceAddresses: spokeAddressPrefixes
            protocols: [
              {
                protocolType: 'Https'
                port: 443
              }
              {
                protocolType: 'Http'
                port: 80
              }
            ]
            targetFqdns: allowedFqdns
          }
        ]
      }
    ]
  }
}

resource firewall 'Microsoft.Network/azureFirewalls@2024-05-01' = {
  name: 'afw-${prefix}-hub'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'AZFW_VNet'
      tier: 'Basic'
    }
    firewallPolicy: {
      id: policy.id
    }
    ipConfigurations: [
      {
        name: 'ipconfig'
        properties: {
          subnet: {
            id: hubVnet.properties.subnets[0].id
          }
          publicIPAddress: {
            id: firewallPip.id
          }
        }
      }
    ]
    managementIpConfiguration: {
      name: 'mgmt-ipconfig'
      properties: {
        subnet: {
          id: hubVnet.properties.subnets[1].id
        }
        publicIPAddress: {
          id: firewallMgmtPip.id
        }
      }
    }
  }
  dependsOn: [
    rules
  ]
}

// ---------- Spokes ----------

// One route table for all workload subnets: default route to the firewall.
// Spoke-to-spoke traffic matches it too, because the spokes are not peered with each other.
resource routeTable 'Microsoft.Network/routeTables@2024-05-01' = {
  name: 'rt-${prefix}-spokes'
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
          nextHopIpAddress: firewall.properties.ipConfigurations[0].properties.privateIPAddress
        }
      }
    ]
  }
}

resource spokes 'Microsoft.Network/virtualNetworks@2024-05-01' = [for (p, i) in spokeAddressPrefixes: {
  name: spokeNames[i]
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        p
      ]
    }
    subnets: [
      {
        name: 'snet-workload'
        properties: {
          addressPrefix: p
          routeTable: {
            id: routeTable.id
          }
        }
      }
    ]
  }
}]

resource hubToSpoke 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = [for (p, i) in spokeAddressPrefixes: {
  parent: hubVnet
  name: 'peer-to-${spokeNames[i]}'
  properties: {
    remoteVirtualNetwork: {
      id: spokes[i].id
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
}]

resource spokeToHub 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-05-01' = [for (p, i) in spokeAddressPrefixes: {
  parent: spokes[i]
  name: 'peer-to-${hubName}'
  properties: {
    remoteVirtualNetwork: {
      id: hubVnet.id
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
}]

// ---------- Test VMs, one per spoke ----------

resource nics 'Microsoft.Network/networkInterfaces@2024-05-01' = [for (p, i) in spokeAddressPrefixes: {
  name: 'nic-${prefix}-vm${i + 1}'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: spokes[i].properties.subnets[0].id
          }
        }
      }
    ]
  }
}]

resource vms 'Microsoft.Compute/virtualMachines@2024-07-01' = [for (p, i) in spokeAddressPrefixes: {
  name: 'vm-${prefix}-${i + 1}'
  location: location
  tags: tags
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: 'vm-${prefix}-${i + 1}'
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
          id: nics[i].id
          properties: {
            deleteOption: 'Delete'
          }
        }
      ]
    }
  }
  dependsOn: [
    hubToSpoke
    spokeToHub
  ]
}]

output firewallPublicIp string = firewallPip.properties.ipAddress
output firewallPrivateIp string = firewall.properties.ipConfigurations[0].properties.privateIPAddress
output vmNames array = [for (p, i) in spokeAddressPrefixes: vms[i].name]
output vmPrivateIps array = [for (p, i) in spokeAddressPrefixes: nics[i].properties.ipConfigurations[0].properties.privateIPAddress]
output allowedFqdns array = allowedFqdns
