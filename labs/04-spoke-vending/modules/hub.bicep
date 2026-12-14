// Minimal hub for lab 04: a virtual network for spokes to peer with.
// In a real platform the hub already exists, with a firewall and DNS (see labs 01 and 02).
//
// Author: Darius James · https://cloudwithdarius.de

param name string
param location string
param addressPrefix string
param tags object = {}

resource hub 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        addressPrefix
      ]
    }
  }
}

output id string = hub.id
output name string = hub.name
