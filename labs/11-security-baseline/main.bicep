// Lab 11: logging, Defender for Cloud and the security baseline
//
// Subscription-scope deployment that gives a landing zone its eyes and ears:
//
//   Central logs       a Log Analytics workspace and the subscription activity log sent to it
//   Who changed RBAC   an activity log alert on every role assignment write
//   Defender for Cloud security contacts, and the Defender plans you choose
//
// Deploy with:
//   New-AzSubscriptionDeployment -Location westeurope -TemplateFile main.bicep -alertEmail you@example.com
//
// Author: Darius James · https://cloudwithdarius.de

targetScope = 'subscription'

metadata name = 'Lab 11: security baseline'
metadata author = 'Darius James'

@description('Short prefix for resource names.')
@minLength(3)
@maxLength(8)
param prefix string

@description('Region for the resource group and the workspace.')
param location string = deployment().location

@description('Email address for security alerts and the RBAC change alert.')
param alertEmail string

@description('Days to keep logs in the workspace. 30 to 730.')
@minValue(30)
@maxValue(730)
param retentionDays int = 90

@description('Defender for Cloud plans to switch on, for example [{ name: \'KeyVaults\' }, { name: \'StorageAccounts\', subPlan: \'DefenderForStorageV2\' }]. Plans are billed per resource.')
param defenderPlans array = []

@description('Tags for the resource group and its resources.')
param tags object = {}

var rgName = 'rg-${prefix}-security'

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: rgName
  location: location
  tags: tags
}

module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoring-${prefix}'
  scope: rg
  params: {
    prefix: prefix
    location: location
    retentionDays: retentionDays
    alertEmail: alertEmail
    tags: tags
  }
}

// Subscription activity log: who did what, to which resource, and whether it worked.
resource activityLog 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'activity-to-${prefix}-law'
  properties: {
    workspaceId: monitoring.outputs.workspaceId
    logs: [for category in [
      'Administrative'
      'Security'
      'ServiceHealth'
      'Alert'
      'Recommendation'
      'Policy'
      'Autoscale'
      'ResourceHealth'
    ]: {
      category: category
      enabled: true
    }]
  }
}

resource securityContact 'Microsoft.Security/securityContacts@2020-01-01-preview' = {
  name: 'default'
  properties: {
    emails: alertEmail
    alertNotifications: {
      state: 'On'
      minimalSeverity: 'High'
    }
    notificationsByRole: {
      state: 'On'
      roles: [
        'Owner'
      ]
    }
  }
}

@batchSize(1)
resource plans 'Microsoft.Security/pricings@2024-01-01' = [for plan in defenderPlans: {
  name: plan.name
  properties: union({
    pricingTier: 'Standard'
  }, contains(plan, 'subPlan') ? { subPlan: plan.subPlan } : {})
}]

output resourceGroupName string = rg.name
output workspaceId string = monitoring.outputs.workspaceId
output workspaceCustomerId string = monitoring.outputs.workspaceCustomerId
output diagnosticSettingName string = activityLog.name
output enabledPlans array = [for plan in defenderPlans: plan.name]
