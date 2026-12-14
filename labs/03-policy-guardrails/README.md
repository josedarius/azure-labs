# Lab 03: Guardrails with Azure Policy

**Level:** Beginner · **Time:** about 30 minutes, plus waiting for policies to take effect · **Cost:** practically free

Permissions decide **who** can deploy. Azure Policy decides **what** can be deployed, whoever does it.
In this lab you assign three built-in policies to a resource group, then try to break each of them
and watch Azure refuse. It is the quickest way to understand why policy is the backbone of every
landing zone.

Read alongside: [Azure from zero, part 1: how Azure is organised](https://cloudwithdarius.de/blog/azure-from-zero-how-azure-is-organised/)

## What you will build

Three policy assignments on one resource group:

| Policy (built-in) | Effect | What it stops |
| --- | --- | --- |
| Allowed locations | Deny | Resources outside the regions you list |
| Require a tag on resources | Deny | Resources without the tag you choose |
| Secure transfer to storage accounts should be enabled | Deny | Storage accounts that accept plain HTTP |

In a real environment you assign these at a management group, so every subscription below inherits
them. A resource group is the safe place to learn, because nothing outside it is affected.

## What you will learn

- The difference between a policy **definition** and a policy **assignment**
- How a Deny effect looks to the person deploying, and what the error code is
- Why `nonComplianceMessages` save you support tickets
- Why Contributor cannot assign policies, and which role can

## Before you start

- **Owner** or **Resource Policy Contributor** on the subscription or resource group. Contributor is
  not enough: assigning policy is deliberately a separate permission.
- PowerShell 7 with the Az modules, and the Bicep CLI.

## Step 1: Assign the policies

```powershell
./deploy.ps1 -ResourceGroupName rg-lab03 -Location westeurope -Prefix lab03
```

Choose your own region, and optionally more allowed regions or a different tag:

```powershell
./deploy.ps1 -ResourceGroupName rg-lab03 -Location westeurope -Prefix lab03 `
    -AllowedLocation westeurope, northeurope -RequiredTagName CostCenter
```

New assignments usually take effect within a few minutes, but Azure allows up to 30. Use the wait to
open the resource group in the portal, go to **Policies**, and look at the assignments. Click one and
find its **definition**: the same definition can be assigned many times, at different scopes, with
different parameters.

## Step 2: Try to break the rules

```powershell
./test.ps1 -ResourceGroupName rg-lab03
```

The script tries four storage accounts:

```text
Check                     Expected          Actual            Pass
-----                     --------          ------            ----
Region eastus             denied by policy  denied by policy  True
No Owner tag              denied by policy  denied by policy  True
HTTPS only switched off   denied by policy  denied by policy  True
Compliant account         created           created           True
```

The compliant one is created and deleted straight away. If the first three show `created`, the
policies are not active yet. Wait ten minutes and run the test again.

## Step 3: See it as a developer would

Now try it by hand, the way someone on an application team would:

```powershell
New-AzStorageAccount -ResourceGroupName rg-lab03 -Name "stlab03$(Get-Random)" `
    -Location westeurope -SkuName Standard_LRS
```

Read the error. It names the policy assignment, and it includes the message from
`nonComplianceMessages` in `main.bicep`: "Every resource needs the Owner tag." Without that message,
all the developer sees is a policy ID and a request to contact an administrator.

## Step 4: Audit instead of deny

Redeploy with enforcement switched off:

```powershell
./deploy.ps1 -ResourceGroupName rg-lab03 -Location westeurope -Prefix lab03 -EnforcementMode DoNotEnforce
```

Rerun the test. Everything is created now, but the resource group's **Compliance** view
shows what would have been denied. This is how you roll out a new Deny policy safely: report first,
fix what it finds, then enforce.

## Step 5: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab03
```

Deleting the resource group removes the assignments with it.

## Going further

- Assign the same three policies at a management group with
  [`bicep/governance/required-tags`](https://github.com/josedarius/azure-toolkit/tree/main/bicep/governance/required-tags)
  from the toolkit as a starting point.
- Add **Inherit a tag from the resource group if missing** with the Modify effect, and see how it fixes
  the missing tag instead of denying the deployment.
- Group the assignments into a **policy initiative** so they are versioned and assigned as one unit.
