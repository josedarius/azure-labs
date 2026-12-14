// Lab 10: policy as code, the landing zone baseline
//
// One custom initiative (policy set) with the guardrails I put on every landing zone,
// defined and assigned at a management group:
//
//   Where things can live   allowed locations for resources and resource groups
//   Who owns them           required tags on resource groups, inherited onto resources
//   Storage                 HTTPS only, TLS 1.2, no anonymous blobs, shared keys audited
//   Key Vault               deletion protection audited
//   Network                 no public IPs on network interfaces (corp landing zones)
//
// Starts with enforcement off: everything is evaluated and reported, nothing is denied.
//
// Deploy at management group scope:
//   New-AzManagementGroupDeployment -ManagementGroupId <id> -Location westeurope -TemplateFile main.bicep
//
// Author: Darius James · https://cloudwithdarius.de

targetScope = 'managementGroup'

metadata name = 'Lab 10: landing zone policy baseline'
metadata author = 'Darius James'

@description('Name of the initiative and the assignment. Assignment names at management group scope are limited to 24 characters.')
@maxLength(24)
param baselineName string = 'lz-baseline'

@description('Regions resources and resource groups may be created in.')
@minLength(1)
param allowedLocations array

@description('Tags every resource group must carry. Each is also inherited onto resources.')
param requiredTags array = [
  'Owner'
  'CostCenter'
  'Environment'
]

@description('Effect for the storage rules. Start with Audit, move to Deny once the estate is clean.')
@allowed([
  'Audit'
  'Deny'
])
param storageEffect string = 'Audit'

@description('DoNotEnforce evaluates and reports only. Default enforces Deny and Modify effects.')
@allowed([
  'Default'
  'DoNotEnforce'
])
param enforcementMode string = 'DoNotEnforce'

@description('Region for the assignment\'s managed identity, used by the Modify policies.')
param location string = deployment().location

var builtIn = {
  allowedLocations: '/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c'
  allowedLocationsRg: '/providers/Microsoft.Authorization/policyDefinitions/e765b5de-1225-4ba3-bd56-1ac6695af988'
  requireTagOnRg: '/providers/Microsoft.Authorization/policyDefinitions/96670d01-0a4d-4649-9c89-2d3abc0a5025'
  inheritTagFromRg: '/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070'
  storageSecureTransfer: '/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9'
  storageMinimumTls: '/providers/Microsoft.Authorization/policyDefinitions/fe83a0eb-a853-422d-aac2-1bffd182c5d0'
  storageNoPublicBlob: '/providers/Microsoft.Authorization/policyDefinitions/4fa4b6c0-31ca-4c0d-b10d-24b96f62a751'
  storageNoSharedKey: '/providers/Microsoft.Authorization/policyDefinitions/8c6a50c6-9ffd-4ae7-986f-5fa6111f9a54'
  keyVaultDeletionProtection: '/providers/Microsoft.Authorization/policyDefinitions/0b60c0b2-2dc2-4e1c-b5c9-abbed971de53'
  nicNoPublicIp: '/providers/Microsoft.Authorization/policyDefinitions/83a86a26-fd1f-447c-b59d-e51f44264114'
}

// Contributor: the role the built-in "Inherit a tag" policy needs to modify tags.
var contributorRoleId = 'b24988ac-6180-42a0-ab88-20f7382dd24c'

var fixedDefinitions = [
  {
    policyDefinitionReferenceId: 'allowed-locations'
    policyDefinitionId: builtIn.allowedLocations
    parameters: {
      listOfAllowedLocations: { value: '[parameters(\'allowedLocations\')]' }
    }
  }
  {
    policyDefinitionReferenceId: 'allowed-locations-rg'
    policyDefinitionId: builtIn.allowedLocationsRg
    parameters: {
      listOfAllowedLocations: { value: '[parameters(\'allowedLocations\')]' }
    }
  }
  {
    policyDefinitionReferenceId: 'storage-https-only'
    policyDefinitionId: builtIn.storageSecureTransfer
    parameters: {
      effect: { value: '[parameters(\'storageEffect\')]' }
    }
  }
  {
    policyDefinitionReferenceId: 'storage-tls12'
    policyDefinitionId: builtIn.storageMinimumTls
    parameters: {
      effect: { value: '[parameters(\'storageEffect\')]' }
      minimumTlsVersion: { value: 'TLS1_2' }
    }
  }
  {
    policyDefinitionReferenceId: 'storage-no-public-blob'
    policyDefinitionId: builtIn.storageNoPublicBlob
    parameters: {
      effect: { value: '[parameters(\'storageEffect\')]' }
    }
  }
  {
    // Audit only: denying shared keys breaks some services that still need them.
    policyDefinitionReferenceId: 'storage-no-shared-key'
    policyDefinitionId: builtIn.storageNoSharedKey
    parameters: {
      effect: { value: 'Audit' }
    }
  }
  {
    policyDefinitionReferenceId: 'keyvault-deletion-protection'
    policyDefinitionId: builtIn.keyVaultDeletionProtection
    parameters: {
      effect: { value: 'Audit' }
    }
  }
  {
    // Belongs on corp landing zones. Platform and online groups need public IPs for gateways and ingress.
    policyDefinitionReferenceId: 'nic-no-public-ip'
    policyDefinitionId: builtIn.nicNoPublicIp
    parameters: {}
  }
]

var requireTagDefinitions = [for tag in requiredTags: {
  policyDefinitionReferenceId: 'require-tag-${toLower(tag)}'
  policyDefinitionId: builtIn.requireTagOnRg
  parameters: {
    tagName: { value: tag }
  }
}]

var inheritTagDefinitions = [for tag in requiredTags: {
  policyDefinitionReferenceId: 'inherit-tag-${toLower(tag)}'
  policyDefinitionId: builtIn.inheritTagFromRg
  parameters: {
    tagName: { value: tag }
  }
}]

var tagMessages = [for tag in requiredTags: {
  policyDefinitionReferenceId: 'require-tag-${toLower(tag)}'
  message: 'Every resource group needs the ${tag} tag.'
}]

resource baseline 'Microsoft.Authorization/policySetDefinitions@2023-04-01' = {
  name: baselineName
  properties: {
    displayName: 'Landing zone baseline'
    description: 'Location, ownership, storage, Key Vault and network guardrails for every landing zone.'
    policyType: 'Custom'
    metadata: {
      category: 'Landing zone'
      version: '1.0.0'
      author: 'Darius James'
    }
    parameters: {
      allowedLocations: {
        type: 'Array'
        metadata: {
          displayName: 'Allowed locations'
          strongType: 'location'
        }
      }
      storageEffect: {
        type: 'String'
        allowedValues: [
          'Audit'
          'Deny'
        ]
        defaultValue: 'Audit'
        metadata: {
          displayName: 'Effect for storage rules'
        }
      }
    }
    policyDefinitions: concat(fixedDefinitions, requireTagDefinitions, inheritTagDefinitions)
  }
}

resource assignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: baselineName
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    displayName: 'Landing zone baseline'
    description: 'Assigned as code. Change it in Git, not in the portal.'
    policyDefinitionId: baseline.id
    enforcementMode: enforcementMode
    parameters: {
      allowedLocations: { value: allowedLocations }
      storageEffect: { value: storageEffect }
    }
    nonComplianceMessages: concat([
      {
        message: 'Blocked by the landing zone baseline. See the policy assignment for the rule and how to fix it.'
      }
      {
        policyDefinitionReferenceId: 'allowed-locations'
        message: 'Resources can only be created in: ${join(allowedLocations, ', ')}.'
      }
      {
        policyDefinitionReferenceId: 'allowed-locations-rg'
        message: 'Resource groups can only be created in: ${join(allowedLocations, ', ')}.'
      }
      {
        policyDefinitionReferenceId: 'nic-no-public-ip'
        message: 'Network interfaces in this landing zone cannot have public IPs. Publish through the hub or Application Gateway instead.'
      }
    ], tagMessages)
  }
}

resource modifyRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(managementGroup().id, assignment.id, contributorRoleId)
  properties: {
    roleDefinitionId: tenantResourceId('Microsoft.Authorization/roleDefinitions', contributorRoleId)
    principalId: assignment.identity.principalId
    principalType: 'ServicePrincipal'
    description: 'Lets the landing zone baseline add inherited tags.'
  }
}

output initiativeId string = baseline.id
output assignmentId string = assignment.id
output principalId string = assignment.identity.principalId
output inheritReferenceIds array = [for tag in requiredTags: 'inherit-tag-${toLower(tag)}']
