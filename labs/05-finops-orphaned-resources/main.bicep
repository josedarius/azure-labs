// Lab 05: hunting orphaned resources
//
// Creates the leftovers that pile up on every real estate, on purpose:
//   - a managed disk that is not attached to anything
//   - a public IP address that is not associated with anything
//   - a network interface with no virtual machine
//   - a network security group with no subnet or NIC
// Plus one of each that IS in use, so you can see the queries tell them apart.
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Lab 05: hunting orphaned resources'
metadata author = 'Darius James'

@description('Short prefix for every resource name.')
@minLength(3)
@maxLength(8)
param prefix string

param location string = resourceGroup().location

@description('Address space for the lab virtual network.')
param vnetAddressPrefix string = '10.50.0.0/24'

@description('Size in GB of the orphaned disk. Keep it small: it is billed while it exists.')
@minValue(4)
param orphanDiskSizeGB int = 4

param tags object = {}

// ---------- In use ----------

resource nsgInUse 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-${prefix}-inuse'
  location: location
  tags: tags
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-${prefix}'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        vnetAddressPrefix
      ]
    }
    subnets: [
      {
        name: 'snet-default'
        properties: {
          addressPrefix: vnetAddressPrefix
          networkSecurityGroup: {
            id: nsgInUse.id
          }
        }
      }
    ]
  }
}

// A public IP attached to a NAT gateway counts as in use, so the queries must skip it.
resource pipInUse 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-${prefix}-inuse'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource natGateway 'Microsoft.Network/natGateways@2024-05-01' = {
  name: 'ng-${prefix}'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIpAddresses: [
      {
        id: pipInUse.id
      }
    ]
  }
}

// ---------- Orphans ----------

resource orphanDisk 'Microsoft.Compute/disks@2024-03-02' = {
  name: 'disk-${prefix}-orphan'
  location: location
  tags: tags
  sku: {
    name: 'Standard_LRS'
  }
  properties: {
    creationData: {
      createOption: 'Empty'
    }
    diskSizeGB: orphanDiskSizeGB
  }
}

resource orphanPip 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-${prefix}-orphan'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource orphanNic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: 'nic-${prefix}-orphan'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: vnet.properties.subnets[0].id
          }
        }
      }
    ]
  }
}

resource orphanNsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-${prefix}-orphan'
  location: location
  tags: tags
}

output expectedOrphans array = [
  orphanDisk.name
  orphanPip.name
  orphanNic.name
  orphanNsg.name
]
output inUse array = [
  nsgInUse.name
  pipInUse.name
  natGateway.name
]
