// Lab 08: budgets and cost alerts
//
// Puts a monthly budget on a resource group, with three alerts:
//   - 50% of the budget actually spent            (heads-up)
//   - 90% of the budget actually spent            (act now)
//   - 100% of the budget forecast for the month   (the one that gives you time to react)
//
// Alerts go to an action group, so you can add Teams, SMS or a webhook later without
// touching the budget.
//
// A budget never stops anything. It watches and tells you. Nothing here costs money.
//
// Author: Darius James · https://cloudwithdarius.de

metadata name = 'Lab 08: budgets and cost alerts'
metadata author = 'Darius James'

@description('Short prefix for resource names.')
@minLength(3)
@maxLength(8)
param prefix string

@description('Monthly budget, in the billing currency of the subscription.')
@minValue(1)
param amount int

@description('Email address that receives the alerts.')
param alertEmail string

@description('First day of the first budget month. Must be the first of a month.')
param startDate string = utcNow('yyyy-MM-01')

@description('Percentages of the budget that trigger an alert on actual spend.')
param actualThresholds array = [
  50
  90
]

@description('Percentage of the budget that triggers an alert on forecast spend.')
param forecastThreshold int = 100

@description('Tags for the action group.')
param tags object = {}

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-${prefix}-cost'
  location: 'global'
  tags: tags
  properties: {
    groupShortName: take('cost${prefix}', 12)
    enabled: true
    emailReceivers: [
      {
        name: 'budget-owner'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
  }
}

var actualNotifications = toObject(actualThresholds, t => 'actual${t}', t => {
  enabled: true
  operator: 'GreaterThanOrEqualTo'
  threshold: t
  thresholdType: 'Actual'
  contactEmails: [
    alertEmail
  ]
  contactGroups: [
    actionGroup.id
  ]
  locale: 'en-us'
})

var forecastNotification = {
  'forecast${forecastThreshold}': {
    enabled: true
    operator: 'GreaterThanOrEqualTo'
    threshold: forecastThreshold
    thresholdType: 'Forecasted'
    contactEmails: [
      alertEmail
    ]
    contactGroups: [
      actionGroup.id
    ]
    locale: 'en-us'
  }
}

// Deployed in a resource group template, so the budget's scope is this resource group.
resource budget 'Microsoft.Consumption/budgets@2023-11-01' = {
  name: 'budget-${prefix}'
  properties: {
    category: 'Cost'
    amount: amount
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: startDate
    }
    notifications: union(actualNotifications, forecastNotification)
  }
}

output budgetId string = budget.id
output budgetName string = budget.name
output actionGroupId string = actionGroup.id
