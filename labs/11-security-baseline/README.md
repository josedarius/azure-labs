# Lab 11: Logging, Defender for Cloud and the security baseline

**Level:** Intermediate · **Time:** about 30 minutes · **Cost:** a few cents of log ingestion, plus any Defender plans you choose

Guardrails stop the obvious mistakes. This lab adds what you need for the rest: a record of who changed
what, an alert on the change that matters most, and Defender for Cloud watching the subscription. It is
the security layer of a landing zone, deployed per subscription from one Bicep file.

Read alongside: [Landing zones, part 4: logging, Defender for Cloud and the security baseline](https://cloudwithdarius.de/blog/landing-zones-security-baseline/)

## What you will build

| Piece | Why |
| --- | --- |
| Log Analytics workspace, local auth off | One place for logs, read with Entra ID only |
| Activity log diagnostic setting | Every control-plane operation, searchable with KQL and kept as long as you choose. The built-in activity log keeps 90 days, one subscription at a time |
| Alert on role assignment writes | Someone just gave someone access. You want to know, every time |
| Defender for Cloud security contact | High-severity alerts reach a person, not just the portal |
| Defender plans (optional) | Threat protection for the resource types you name |

## Before you start

- **Owner** on a test subscription, or Contributor plus Security Admin.
- PowerShell 7 with Az.Accounts, Az.Resources, Az.Monitor, Az.Security and Az.OperationalInsights, and the Bicep CLI.
- Decide on Defender plans before you run it. Foundational posture management (recommendations and
  secure score) is free. Paid plans are billed per resource: check the pricing page for the ones you pick.

## Step 1: Deploy

Without paid plans:

```powershell
./deploy.ps1 -Prefix lab11 -Location westeurope -AlertEmail you@example.com
```

With two plans that are cheap on a small subscription:

```powershell
./deploy.ps1 -Prefix lab11 -Location westeurope -AlertEmail you@example.com -DefenderPlan KeyVaults, Arm
```

## Step 2: Make some noise

Give yourself a harmless role on the new resource group, then take it away again:

```powershell
$me = (Get-AzADUser -SignedIn).Id
New-AzRoleAssignment -ObjectId $me -RoleDefinitionName Reader -ResourceGroupName rg-lab11-security
Remove-AzRoleAssignment -ObjectId $me -RoleDefinitionName Reader -ResourceGroupName rg-lab11-security
```

Within a few minutes you get an email from the RBAC alert. Read it: it names the caller, the scope and the
time. That is the first thing you want to know during an incident, and now it arrives on its own.

## Step 3: Check the baseline

Give the activity log about 15 minutes to reach the workspace, then:

```powershell
./test.ps1
```

```text
Check                     Pass
-----                     ----
Activity log to workspace True
Security contact set      True
Defender plan KeyVaults   True
Defender plan Arm         True

Most frequent changes in the last 24 hours:
Caller             OperationNameValue                                  Operations
------             ------------------                                  ----------
you@example.com    MICROSOFT.AUTHORIZATION/ROLEASSIGNMENTS/WRITE                1
you@example.com    MICROSOFT.AUTHORIZATION/ROLEASSIGNMENTS/DELETE               1
...

Secure score: 31 of 58 (53 %)
PASS: logging, alerting and Defender for Cloud basics are in place.
```

## Step 4: Read the secure score properly

Open **Microsoft Defender for Cloud > Recommendations**. Sort by **potential score increase**, not by
severity. The top three items are usually quick, and each one is a concrete change: enable MFA for owners,
restrict a storage account, remove a public IP. Fix one, and watch the score move the next day.

## Step 5: Clean up

```powershell
./cleanup.ps1
```

This removes the diagnostic setting and the security resource group, and switches the lab's Defender plans
back to Free. The security contact stays: there is no good reason for a subscription to be without one.

## Going further

- In a real landing zone the workspace lives in the **management** subscription, and every subscription's
  activity log goes there. Deploy it once, then assign the built-in policy that configures activity logs
  for every subscription under a management group.
- Export Defender alerts and recommendations to the workspace with **continuous export**, so they sit next
  to the activity log and you can join them in one query.
- Connect the workspace to Microsoft Sentinel when you need correlation and incident handling.
