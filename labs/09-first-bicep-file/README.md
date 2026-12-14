# Lab 09: From portal to code, your first Bicep file

**Level:** Beginner · **Time:** about 30 minutes · **Cost:** one storage account, cents per month

Everything in the earlier labs came with a ready-made template. This one is about the template itself:
how a Bicep file is put together, why a parameter file matters, and the two habits that make
infrastructure as code worth the effort: **preview before you deploy**, and **deploy the same thing
twice and get the same result**.

Read alongside: [Azure from zero, part 8: from portal to code](https://cloudwithdarius.de/blog/azure-from-zero-first-bicep-file/)

## What is in the folder

| File | What it teaches |
| --- | --- |
| `main.bicep` | Parameters with decorators, variables, a module call, outputs |
| `modules/storage.bicep` | A small reusable module with secure defaults and a loop over containers |
| `main.bicepparam` | Values kept out of the template, read from environment variables like a pipeline would |
| `deploy.ps1` | Preview with what-if, then deploy |
| `test.ps1` | Checks the result, proves a second deployment changes nothing, and can simulate drift |

## Before you start

- **Contributor** on a subscription or resource group.
- PowerShell 7 with Az.Accounts, Az.Resources and Az.Storage. Az 11 or later reads `.bicepparam` files directly.
- The Bicep CLI, and ideally VS Code with the Bicep extension so you get IntelliSense while you read.

## Step 1: Read the template before you run it

Open `main.bicep` and find the four building blocks:

1. **Parameters** at the top. `@allowed`, `@minLength` and `@description` are checked before anything is deployed, so a typo in `environment` fails in seconds, not halfway through.
2. **Variables**. `storageName` builds a globally unique name from the prefix, the environment and `uniqueString(resourceGroup().id)`. Same resource group, same name, every time.
3. **A module**. `modules/storage.bicep` holds the storage account. The main file only decides *which* settings to pass, such as zone-redundant storage for prod.
4. **Outputs**. The storage account name and endpoint, for scripts and other templates to use.

Then compile it to see what Azure actually receives:

```powershell
bicep build ./main.bicep --stdout | Select-Object -First 40
```

## Step 2: Preview and deploy

```powershell
./deploy.ps1 -ResourceGroupName rg-lab09 -Location westeurope -Prefix lab09 -Owner you@example.com
```

Before anything happens you see the what-if preview: green `+` for resources that will be created.
Read it, then confirm. This is the habit that matters most. In a pipeline, the same preview runs on
every pull request so a reviewer sees what will change, not just which lines changed.

## Step 3: Deploy again

```powershell
./test.ps1 -ResourceGroupName rg-lab09 -Prefix lab09 -Owner you@example.com
```

```text
Check                    Actual Pass
-----                    ------ ----
HTTPS only               True   True
Minimum TLS 1.2          TLS1_2 True
No anonymous blob access False  True
Shared keys off          False  True
Environment tag          dev    True

Change   Count
------   -----
NoChange     4

PASS: settings match the template, and deploying again changes nothing.
```

Deployments are **declarative**: you describe the end state, not the steps. Running the same template
again is safe, and it is how you put things back when someone changes them by hand.

## Step 4: Drift, on purpose

```powershell
./test.ps1 -ResourceGroupName rg-lab09 -Prefix lab09 -Owner you@example.com -SimulateDrift
```

The script lowers the minimum TLS version the way someone might in the portal at 2 a.m. what-if now
shows a `~ Modify` with `minimumTlsVersion: "TLS1_0" => "TLS1_2"`. Run `deploy.ps1` again and the
template wins. Then think about what would stop the change happening at all: that is what Azure
Policy is for, in [Lab 10](../10-policy-baseline).

<details>
<summary>Why does what-if sometimes show changes I did not make?</summary>

Some resource providers return properties differently from how they were sent, which what-if reports
as a modification. It is called noise. Read the property list: if the "change" is a default value or
a formatting difference, it is noise. If it is a setting you care about, it is drift.
</details>

## Step 5: The same template, another environment

```powershell
./deploy.ps1 -ResourceGroupName rg-lab09 -Location westeurope -Prefix lab09 -Environment prod -Owner you@example.com
```

A second storage account appears, this one `Standard_ZRS` and tagged `prod`. Nothing in the template
or the parameter file was edited.

## Step 6: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab09
```

## Going further

- Export a resource group from the portal (**Export template**), decompile it with
  `bicep decompile`, and compare it with `main.bicep`. You will see why exported templates are a
  starting point and never the finished article.
- Publish `modules/storage.bicep` to a private Bicep registry in Azure Container Registry and reference
  it with `br:` instead of a relative path.
- Run what-if in a GitHub Actions workflow on every pull request.
