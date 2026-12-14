# Lab 08: Budgets and cost alerts

**Level:** Beginner · **Time:** about 20 minutes, plus a day for cost data to arrive · **Cost:** free

Nobody in Azure gets a bill shock because the cloud is expensive. They get it because nobody was
watching. In this lab you put a monthly budget on a resource group with three alerts, then read
back what it sees. It takes twenty minutes and it is the cheapest insurance you will ever buy.

Read alongside: [Azure from zero, part 7: cost basics](https://cloudwithdarius.de/blog/azure-from-zero-cost-basics/)

## What you will build

| Resource | Purpose |
| --- | --- |
| Budget on the resource group | Monthly amount, reset on the first of every month |
| Alert at 50% actual spend | A heads-up, nothing to do yet |
| Alert at 90% actual spend | Look now, before the month runs out |
| Alert at 100% forecast spend | The useful one: Azure expects you to overshoot, and there is still time to act |
| Action group | Receives the alerts, so you can add Teams, SMS or a webhook later without touching the budget |

## What you will learn

- What a budget does, and the one thing it never does: **stop** anything
- Why forecast alerts beat actual-spend alerts
- How long cost data takes to arrive, and why your first day of alerts will be quiet
- Where budgets belong in a real landing zone

## Before you start

- **Contributor** on the resource group. To read cost data only, **Cost Management Reader** is enough.
- PowerShell 7 with Az.Accounts and Az.Resources, and the Bicep CLI.
- A resource group that costs something makes the lab more interesting. If you still have the Lab 07
  resource group, use that one: its App Service plan is billed by the hour.

## Step 1: Create the budget

```powershell
./deploy.ps1 -ResourceGroupName rg-lab07 -Location westeurope -Prefix lab08 `
    -Amount 20 -AlertEmail you@example.com
```

The amount is in the billing currency of your subscription. Pick something just above what the
resource group should cost in a month, so the alerts mean something.

You will get an email from Azure confirming you were added to the action group. That proves the
email route works before you ever need it.

## Step 2: Read the budget back

```powershell
./test.ps1 -ResourceGroupName rg-lab07
```

```text
Budget:    20.00 EUR per month, starting 2026-12-01
Spent:     11.50 EUR (57.5%)
Forecast:  24.10 EUR (120.5%)

Alert        Type       Threshold At        Crossed Enabled
-----        ----       --------- --        ------- -------
actual50     Actual     50%       10.00 EUR    True    True
actual90     Actual     90%       18.00 EUR   False    True
forecast100  Forecasted 100%      20.00 EUR    True    True
```

On a brand-new budget everything may be zero. Cost data reaches Cost Management 8 to 24 hours after
usage, and budgets are evaluated on that data. Come back tomorrow.

## Step 3: Look at the forecast

In the portal, open the resource group, then **Cost Management > Budgets**, and open the budget. The
chart shows actual spend as a solid line and the forecast as a dashed one. In the example above,
the forecast alert has already fired while actual spend is only just past half. That is the point
of forecast alerts: they warn you while there is still most of the month left to do something.

## Step 4: See where the money goes

A budget tells you **that** you are spending. To see **on what**, use
[`Get-CostBreakdown.ps1`](https://github.com/josedarius/azure-toolkit/blob/main/powershell/finops/Get-CostBreakdown.ps1)
from the toolkit:

```powershell
./Get-CostBreakdown.ps1 -ResourceGroupName rg-lab07 -GroupBy ServiceName
./Get-CostBreakdown.ps1 -TagName CostCenter
```

The second one, run against a whole subscription, shows how much spend nobody owns.

## Step 5: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab07
```

This removes only the budget and the action group, so the resource group and anything else in it
stay. If you created a resource group just for this lab, delete it all with `-RemoveResourceGroup`.

## Going further

- Put a budget on the **subscription** as well. Resource group budgets help the team, the subscription
  budget helps whoever pays.
- Add a webhook or an Automation runbook to the action group. A budget cannot stop resources, but a
  runbook triggered by it can, for example by shutting down a sandbox at 100%.
- Turn on **cost anomaly alerts** on the subscription. Budgets catch slow overspend, anomaly alerts
  catch the sudden jump on a Tuesday afternoon.
- Deploy budgets with subscription vending (Lab 04), so no subscription ever exists without one.
