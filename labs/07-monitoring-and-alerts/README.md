# Lab 07: Monitoring and alerts

**Level:** Beginner · **Time:** about 45 minutes · **Cost:** a few cents an hour while it runs

The web app from [lab 06](../06-web-app-managed-identity) works. This lab makes sure you find out
when it stops working, before your users do. You add Application Insights, a test that calls the
app from several regions every five minutes, and two alerts that email you. Then you break the app
on purpose and watch the alerts arrive.

Read alongside: [Azure from zero, part 6: monitoring and alerts from day one](https://cloudwithdarius.de/blog/azure-from-zero-monitoring-and-alerts/)

## What you will build

```text
  Availability test (3 regions, every 5 min) ──► App Service web app ──► Storage (keys off)
                                                      │
                                       OpenTelemetry, signed in with the managed identity
                                                      ▼
                                 Application Insights (local auth OFF) ──► Log Analytics
                                                      │
                      ┌───────────────────────────────┴───────────────────────────────┐
           Alert: 2+ test locations fail                          Alert: > 5 failed requests / 5 min
                      └──────────────────────────► Action group ──► email ◄─────────────┘
```

## What you will learn

- How to send telemetry to Application Insights with a managed identity instead of an instrumentation key
- The difference between an availability test (outside in) and request telemetry (inside out)
- How metric alerts and log alerts differ, and when to use each
- What a useful alert looks like, and what it does not

## Before you start

Same as lab 06: Owner or User Access Administrator on a subscription or resource group, PowerShell 7
with the Az modules, and the Bicep CLI. You also need an email address you can read, for the alerts.

## Step 1: Deploy

```powershell
./deploy.ps1 -ResourceGroupName rg-lab07 -Location westeurope -Prefix lab07 -AlertEmail you@example.com
```

Azure sends a short email to say you have been added to an action group. That is expected.

## Step 2: Look at what changed in the app

Open `app/app.py`. Two lines matter:

```python
from azure.monitor.opentelemetry import configure_azure_monitor

configure_azure_monitor(credential=credential)
```

Passing the credential is what lets Application Insights run with **local authentication switched
off**. The connection string in the app settings only says where to send data. Without the managed
identity and its **Monitoring Metrics Publisher** role, Application Insights rejects the telemetry.

Note also that `configure_azure_monitor` runs before Flask is imported. That is how the Flask
instrumentation gets in place, so every request is recorded without any extra code.

## Step 3: Test

```powershell
./test.ps1 -ResourceGroupName rg-lab07
```

```text
Check                                Result                   Pass
-----                                ------                   ----
Requests reach Application Insights  20 requests, 0 failed    True
Availability test is running         6 runs, 6 passed         True
Availability alert enabled           True                     True
Failed requests alert enabled        True                     True
```

Telemetry takes a few minutes to arrive, and the availability test runs every five minutes, so the
script waits. If it still fails, give it another five minutes and run it again.

## Step 4: Break it, and wait for the email

Remove the web app's permission to read storage, as in lab 06:

```powershell
$app = Get-AzWebApp -ResourceGroupName rg-lab07 | Select-Object -First 1
$storage = Get-AzStorageAccount -ResourceGroupName rg-lab07 | Select-Object -First 1
Remove-AzRoleAssignment -ObjectId $app.Identity.PrincipalId `
    -RoleDefinitionName 'Storage Blob Data Reader' -Scope $storage.Id
```

Then run the test again to generate some failing requests. Within ten to fifteen minutes you should
receive two emails:

1. **Failed requests**: the log alert counted more than five failures in five minutes.
2. **Availability**: the test failed from at least two regions.

Open the Application Insights resource and look at **Failures**. You can see the 403 responses, the
exact error from storage, and when it started. That is the first place to go in a real incident.

Run `./deploy.ps1` again to put the role back. Both alerts resolve on their own, and you get an email
for that too.

## Step 5: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab07
```

## Going further

- Add an alert on response time, for example the 95th percentile over two seconds.
- Send the alerts to Microsoft Teams or a ticketing system through the action group instead of email.
- Build a workbook with requests, failures and availability side by side for the team's daily check.
