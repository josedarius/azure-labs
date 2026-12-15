# Lab 13: Terraform on Azure, state, backends and providers

**Level:** Intermediate · **Time:** about 40 minutes · **Cost:** a virtual network and a small storage account, cents per month

The same kind of network you built with Bicep in earlier labs, now in Terraform. The resources are the easy
part. The lab is really about the one file Bicep does not have: **state**. Where it lives, who can read it,
how it is locked, and how you get it back when something goes wrong.

Read alongside: [Terraform on Azure: state, backends and providers](https://cloudwithdarius.de/blog/terraform-on-azure-state-backends-providers/)

## What is in the folder

| File | What it teaches |
| --- | --- |
| `bootstrap-state.ps1` | A storage account for state: Entra ID only, versioning, soft delete, a delete lock, one scoped role |
| `infra/versions.tf` | Provider and Terraform version constraints, and a partial `azurerm` backend |
| `infra/variables.tf` | Typed variables with validation |
| `infra/main.tf` | A VNet with subnets and NSGs, using `for_each` and `cidrsubnets` |
| `deploy.ps1` | init, plan to a file, apply exactly that plan |
| `test.ps1` | Checks the state storage and proves Azure matches the code with `-detailed-exitcode` |
| `cleanup.ps1` | Destroys in the right order: infrastructure first, state last |

## Before you start

- **Owner** on a test subscription (the bootstrap creates a role assignment and a lock).
- Terraform 1.6 or later, the Azure CLI, and PowerShell 7 with Az.Accounts, Az.Resources and Az.Storage.
- Sign in twice, to the same subscription: `Connect-AzAccount` for the scripts and `az login` for Terraform.

## Step 1: Create the state storage

```powershell
./bootstrap-state.ps1 -Prefix lab13 -Location westeurope
```

This is the only part of the lab that is not Terraform, on purpose: Terraform cannot store its state in a
storage account it has not created yet. Look at `infra/backend.hcl` afterwards. It names the account,
container and key, and nothing else. No access key, because there is none to use.

## Step 2: Plan and apply

```powershell
./deploy.ps1 -Prefix lab13 -Location westeurope -Owner you@example.com
```

Read the plan before you confirm: `+` create, `~` update in place, `-/+` replace. The script applies the
**saved plan file**, so what you approved is exactly what runs, even if someone changes the code in between.

Then open the storage account in the portal and find `lab13/dev.tfstate` in the `tfstate` container. Open
**Versions**: every apply that changed something left a version behind.

## Step 3: Prove Azure matches the code

```powershell
./test.ps1 -Prefix lab13
```

`terraform plan -detailed-exitcode` returns 0 when nothing would change. That one number is the cheapest
drift detection you will ever set up: run it on a schedule and alert on anything other than 0.

## Step 4: Drift, on purpose

```powershell
./test.ps1 -Prefix lab13 -SimulateDrift
```

The script tags the resource group outside Terraform. The plan now shows the tag being removed, because the
code is the source of truth. Run `deploy.ps1` again to put it back, or add the tag to the code if it should stay.

## Step 5: Watch the lock

Open two terminals and run `deploy.ps1` in both at the same time. The second one waits and then fails with
`Error acquiring the state lock`. The backend took a lease on the state blob, and only one writer gets it.
That is what stops two pipelines from corrupting the same state.

## Step 6: Clean up

```powershell
./cleanup.ps1 -Prefix lab13 -RemoveState
```

Infrastructure first, state last. Delete the state first and you are left with resources Terraform no longer
knows exist.

## Going further

- Run the same code from the [Lab 12](../12-pipeline-workload-identity) pipeline: `azure/login` with OIDC,
  `ARM_USE_OIDC=true`, and the pipeline identity given Storage Blob Data Contributor on the state account.
- Put the state account behind a private endpoint and run the pipeline on a self-hosted runner in the VNet.
- Recover a broken state from a previous blob version, then run `terraform plan` to confirm it matches Azure.
