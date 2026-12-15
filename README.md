# azure-labs

[![CI](https://github.com/josedarius/azure-labs/actions/workflows/ci.yml/badge.svg)](https://github.com/josedarius/azure-labs/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-0F6CBD.svg)](LICENSE)
[![Blog](https://img.shields.io/badge/blog-cloudwithdarius.de-FFB000.svg)](https://cloudwithdarius.de/learn/)

Hands-on Azure labs you deploy into your own subscription, test, break on purpose, and tear down again.
Each lab goes with a post or a learning path on [cloudwithdarius.de](https://cloudwithdarius.de/learn/).

## Labs

| # | Lab | Level | Topics |
| --- | --- | --- | --- |
| 01 | [Hub-spoke network with central DNS](labs/01-hub-spoke-central-dns) | Intermediate | VNet peering, DNS Private Resolver, Private Endpoints, Private DNS zones |
| 02 | [Azure Firewall in the hub, with forced routing](labs/02-hub-firewall-forced-routing) | Intermediate | Azure Firewall, firewall policy, route tables, east-west traffic |
| 03 | [Guardrails with Azure Policy](labs/03-policy-guardrails) | Beginner | Policy assignments, Deny effect, non-compliance messages, enforcement mode |
| 04 | [Spoke vending](labs/04-spoke-vending) | Intermediate | Subscription-scope deployments, peering, NSG baseline, request validation, team RBAC |
| 05 | [Hunting orphaned resources](labs/05-finops-orphaned-resources) | Beginner | FinOps, Resource Graph, safe clean-up with WhatIf |
| 06 | [A web app with no secrets](labs/06-web-app-managed-identity) | Beginner | App Service, managed identity, data-plane RBAC, shared keys off |
| 07 | [Monitoring and alerts](labs/07-monitoring-and-alerts) | Beginner | Application Insights with Entra auth, availability tests, metric and log alerts |
| 08 | [Budgets and cost alerts](labs/08-budgets-and-cost-alerts) | Beginner | Budgets, forecast alerts, action groups, cost data latency |
| 09 | [From portal to code, your first Bicep file](labs/09-first-bicep-file) | Beginner | Bicep parameters, modules, .bicepparam files, what-if, repeatable deployments, drift |
| 10 | [Policy as code, the landing zone baseline](labs/10-policy-baseline) | Intermediate | Custom initiatives, management group assignments, report-only rollout, remediation |
| 11 | [Logging, Defender for Cloud and the security baseline](labs/11-security-baseline) | Intermediate | Activity log to Log Analytics, RBAC change alerts, security contacts, Defender plans, secure score |
| 12 | [A Bicep pipeline with workload identity federation](labs/12-pipeline-workload-identity) | Intermediate | GitHub Actions, OIDC without secrets, what-if on pull requests, environment approvals |

More labs are added as the learning paths grow.

## How every lab works

Each lab folder has the same core files:

| File | Purpose |
| --- | --- |
| `README.md` | The walkthrough: what you build, why, and what to look for |
| `deploy.ps1` | Deploys the lab. Every value is a parameter, nothing is tied to one subscription or region |
| `test.ps1` | Checks that the lab works the way it should |
| `cleanup.ps1` | Deletes everything the lab created. Supports `-WhatIf` |

## What you need

- An Azure subscription where you can create resource groups
- PowerShell 7 and the Az modules: `Install-Module Az -Scope CurrentUser`
- The [Bicep CLI](https://learn.microsoft.com/azure/azure-resource-manager/bicep/install)

## About cost

Labs use the smallest SKUs that still show the real behaviour, but they are not free. Run
`cleanup.ps1` as soon as you are done. Use a subscription with a budget alert, and never run labs
in a subscription that holds production workloads.

## Licence

[MIT](LICENSE) © Darius James
