// Lab 12: the template the pipeline deploys (the same one as Lab 09)
//
// A storage account with secure defaults, built from a small reusable module.
// The parameter file main.bicepparam supplies the values, so the same template
// can be deployed to dev, test and prod without editing it.
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Lab 12: pipeline-deployed storage'
metadata author = 'Darius James'

@description('Short prefix for resource names, 3 to 8 lowercase letters or digits.')
@minLength(3)
@maxLength(8)
param prefix string

@description('Environment this deployment is for. Drives naming, redundancy and tags.')
@allowed([
  'dev'
  'test'
  'prod'
])
param environment string = 'dev'

@description('Region for the resources. Defaults to the resource group region.')
param location string = resourceGroup().location

@description('Blob containers to create.')
param containers array = [
  'uploads'
  'reports'
]

@description('Extra tags. Environment and ManagedBy are always added.')
param tags object = {}

// Variables keep the logic in one place: change the rule here, not in five resources.
var allTags = union(tags, {
  Environment: environment
  ManagedBy: 'Bicep'
})

// Storage account names are global, 3 to 24 characters, lowercase letters and digits.
// uniqueString() gives a short, stable suffix derived from the resource group.
var storageName = toLower('st${prefix}${environment}${take(uniqueString(resourceGroup().id), 6)}')

module storage 'modules/storage.bicep' = {
  name: 'storage-${prefix}-${environment}'
  params: {
    name: storageName
    location: location
    sku: environment == 'prod' ? 'Standard_ZRS' : 'Standard_LRS'
    containers: containers
    tags: allTags
  }
}

output storageAccountName string = storage.outputs.name
output blobEndpoint string = storage.outputs.blobEndpoint
