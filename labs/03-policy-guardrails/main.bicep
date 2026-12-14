// Lab 03: guardrails with Azure Policy
//
// Assigns three built-in policies to the lab's resource group:
//   - Allowed locations                         (Deny anything outside the listed regions)
//   - Require a tag on resources                (Deny resources without the tag)
//   - Secure transfer to storage accounts       (Deny storage accounts that allow plain HTTP)
//
// Nothing here costs money. Policy assignments are free; the test script creates and
// deletes one small storage account.
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Lab 03: guardrails with Azure Policy'
metadata author = 'Darius James'

@description('Regions resources in this resource group may be created in.')
param allowedLocations array = [
  resourceGroup().location
]

@description('Tag every resource in this resource group must carry.')
param requiredTagName string = 'Owner'

@description('Default enforces the policies. DoNotEnforce evaluates and reports, but denies nothing.')
@allowed([
  'Default'
  'DoNotEnforce'
])
param enforcementMode string = 'Default'

@description('Short prefix for assignment names.')
@minLength(3)
@maxLength(8)
param prefix string

var builtIn = {
  allowedLocations: '/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c'
  requireTagOnResources: '/providers/Microsoft.Authorization/policyDefinitions/871b6d14-10aa-478d-b590-94f262ecfa99'
  storageSecureTransfer: '/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9'
}

resource allowedLocationsAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: '${prefix}-allowed-locations'
  properties: {
    displayName: 'Lab 03: allowed locations'
    policyDefinitionId: builtIn.allowedLocations
    enforcementMode: enforcementMode
    parameters: {
      listOfAllowedLocations: {
        value: allowedLocations
      }
    }
    nonComplianceMessages: [
      {
        message: 'Resources in this resource group can only be created in: ${join(allowedLocations, ', ')}.'
      }
    ]
  }
}

resource requireTagAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: '${prefix}-require-${toLower(requiredTagName)}'
  properties: {
    displayName: 'Lab 03: require ${requiredTagName} tag'
    policyDefinitionId: builtIn.requireTagOnResources
    enforcementMode: enforcementMode
    parameters: {
      tagName: {
        value: requiredTagName
      }
    }
    nonComplianceMessages: [
      {
        message: 'Every resource needs the ${requiredTagName} tag.'
      }
    ]
  }
}

resource secureTransferAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: '${prefix}-storage-https-only'
  properties: {
    displayName: 'Lab 03: storage accounts must use HTTPS only'
    policyDefinitionId: builtIn.storageSecureTransfer
    enforcementMode: enforcementMode
    parameters: {
      effect: {
        value: 'Deny'
      }
    }
    nonComplianceMessages: [
      {
        message: 'Storage accounts must have secure transfer (HTTPS only) enabled.'
      }
    ]
  }
}

output assignmentIds array = [
  allowedLocationsAssignment.id
  requireTagAssignment.id
  secureTransferAssignment.id
]
output requiredTagName string = requiredTagName
output allowedLocations array = allowedLocations
