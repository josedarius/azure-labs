// Workspace, action group and an alert on RBAC changes for Lab 11.
// Author: Darius James · https://cloudwithdarius.de

param prefix string
param location string
param retentionDays int
param alertEmail string
param tags object = {}

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'law-${prefix}-security'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: retentionDays
    features: {
      disableLocalAuth: true
    }
  }
}

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-${prefix}-security'
  location: 'global'
  tags: tags
  properties: {
    groupShortName: take('sec${prefix}', 12)
    enabled: true
    emailReceivers: [
      {
        name: 'security-owner'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
  }
}

// Fires on every role assignment written anywhere in the subscription.
// Quiet in a well-run subscription, which is exactly why it is worth having.
resource rbacAlert 'Microsoft.Insights/activityLogAlerts@2020-10-01' = {
  name: 'alert-${prefix}-rbac-change'
  location: 'global'
  tags: tags
  properties: {
    description: 'A role assignment was created or changed in this subscription.'
    enabled: true
    scopes: [
      subscription().id
    ]
    condition: {
      allOf: [
        {
          field: 'category'
          equals: 'Administrative'
        }
        {
          field: 'operationName'
          equals: 'Microsoft.Authorization/roleAssignments/write'
        }
        {
          field: 'status'
          equals: 'Succeeded'
        }
      ]
    }
    actions: {
      actionGroups: [
        {
          actionGroupId: actionGroup.id
        }
      ]
    }
  }
}

output workspaceId string = workspace.id
output workspaceCustomerId string = workspace.properties.customerId
output actionGroupId string = actionGroup.id
