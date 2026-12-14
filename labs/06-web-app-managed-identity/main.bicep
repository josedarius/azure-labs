// Lab 06: a web app with no secrets
//
// An App Service web app reads a blob from a storage account using its managed
// identity. The storage account has shared key access switched off, so there is
// no key or connection string that could work even if someone found one.
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Lab 06: web app with no secrets'
metadata author = 'Darius James'

@description('Short prefix for every resource name. Lowercase letters and digits only.')
@minLength(3)
@maxLength(8)
param prefix string

param location string = resourceGroup().location

@description('App Service plan SKU. B1 is the smallest tier that runs Linux apps around the clock.')
param planSku string = 'B1'

@description('Python runtime for the web app.')
param pythonVersion string = '3.12'

@description('Container the app reads from.')
param containerName string = 'content'

@description('Blob the app reads.')
param blobName string = 'message.txt'

@description('Object ID of the person or identity running the deployment. Gets Storage Blob Data Contributor so it can upload the test blob.')
param deployerObjectId string

@description('Principal type of the deployer.')
@allowed([
  'User'
  'ServicePrincipal'
  'Group'
])
param deployerPrincipalType string = 'User'

param tags object = {}

var roles = {
  blobDataReader: '2a2b9908-6ea1-4ae2-8e65-a410df84e7d1'
  blobDataContributor: 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
}

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: take('st${prefix}${uniqueString(resourceGroup().id)}', 24)
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: {
    name: 'Standard_LRS'
  }
  properties: {
    allowSharedKeyAccess: false
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    defaultToOAuthAuthentication: true
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  parent: storage
  name: 'default'
}

resource container 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: blobService
  name: containerName
  properties: {
    publicAccess: 'None'
  }
}

resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: 'asp-${prefix}'
  location: location
  tags: tags
  kind: 'linux'
  sku: {
    name: planSku
  }
  properties: {
    reserved: true
  }
}

resource site 'Microsoft.Web/sites@2024-04-01' = {
  name: 'app-${prefix}-${uniqueString(resourceGroup().id)}'
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'PYTHON|${pythonVersion}'
      minTlsVersion: '1.2'
      ftpsState: 'Disabled'
      healthCheckPath: '/health'
      appSettings: [
        {
          name: 'STORAGE_ACCOUNT_URL'
          value: storage.properties.primaryEndpoints.blob
        }
        {
          name: 'CONTAINER_NAME'
          value: containerName
        }
        {
          name: 'BLOB_NAME'
          value: blobName
        }
        {
          name: 'SCM_DO_BUILD_DURING_DEPLOYMENT'
          value: 'true'
        }
      ]
    }
  }
}

// The web app may read blobs in this one storage account. Nothing more.
resource appReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storage
  name: guid(storage.id, site.id, roles.blobDataReader)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.blobDataReader)
    principalId: site.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// The deployer may upload the test blob. Without this, even an Owner cannot write
// data, because Owner is a control-plane role and shared keys are switched off.
resource deployerContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storage
  name: guid(storage.id, deployerObjectId, roles.blobDataContributor)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.blobDataContributor)
    principalId: deployerObjectId
    principalType: deployerPrincipalType
  }
}

output webAppName string = site.name
output webAppUrl string = 'https://${site.properties.defaultHostName}'
output storageAccountName string = storage.name
output containerName string = containerName
output blobName string = blobName
output appRoleAssignmentId string = appReader.id
