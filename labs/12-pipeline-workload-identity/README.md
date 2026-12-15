# Lab 12: A Bicep pipeline with workload identity federation

**Level:** Intermediate · **Time:** about 45 minutes · **Cost:** one storage account, cents per month

The last step from "I deploy from my laptop" to "the platform deploys itself". You set up a GitHub Actions
pipeline that previews every change on the pull request and deploys only after a merge and an approval,
and it signs in to Azure **without a single secret**.

Read alongside: [Pipelines with workload identity federation](https://cloudwithdarius.de/blog/pipelines-workload-identity-federation/)

## How it fits together

| Event | Job | Identity used | What happens |
| --- | --- | --- | --- |
| Pull request | `validate`, `preview` | federated subject `pull_request` | Lint, build, what-if, result posted as a PR comment |
| Merge to `main` | `validate`, `deploy` | federated subject `environment:production` | Waits for a reviewer to approve, then deploys |

GitHub issues each job a short-lived OIDC token that says which repository, branch, environment or event
it came from. Entra ID trusts that token only when those claims match a federated credential on the app.
There is nothing to copy, rotate or leak.

## What is in the folder

| File | Purpose |
| --- | --- |
| `infra/` | The Bicep template and parameter file from Lab 09, now deployed by the pipeline |
| `workflow/infrastructure.yml` | The GitHub Actions workflow |
| `setup-federation.ps1` | Creates the app registration, two federated credentials and one role assignment |
| `test.ps1` | Proves the identity has no secrets, trusts one repository and holds one role |
| `cleanup.ps1` | Removes the app registration and the resource group |

## Before you start

- A GitHub repository of your own for the exercise, for example `infra-demo`. Private is fine.
- Permission to create app registrations in Entra ID, and **Owner** on a test subscription.
- PowerShell 7 with Az.Accounts and Az.Resources. The GitHub CLI (`gh`) is optional but saves typing.

## Step 1: Copy the files into your repository

```text
infra-demo/
├── .github/workflows/infrastructure.yml   <- from workflow/infrastructure.yml
└── infra/
    ├── main.bicep
    ├── main.bicepparam
    └── modules/storage.bicep
```

Commit and push to `main`. The deploy job will fail for now, because Azure does not trust the repository
yet. That is the point of the next step.

## Step 2: Set up the trust

```powershell
./setup-federation.ps1 -GitHubOwner your-user -Repository infra-demo `
    -ResourceGroupName rg-lab12 -Location westeurope -Prefix lab12 -Owner you@example.com -SetGitHubVariables
```

The script creates the app, trusts exactly two subjects from your repository, grants Contributor on
`rg-lab12` only, and sets six repository **variables**. They are IDs, not secrets: knowing a client ID does
not let anyone sign in.

## Step 3: Protect the environment

In the repository, open **Settings > Environments**, create `production`, add yourself under **Required
reviewers**, and limit it to the `main` branch. Now a deployment cannot start without a human saying yes,
and the federated credential for `environment:production` cannot be used from any other branch.

## Step 4: Open a pull request

Create a branch, change something small in `infra/main.bicepparam` (add a tag, or a third container),
push, and open a pull request. Within a minute or two the `preview` job comments on the PR:

```text
### What-if for `rg-lab12`

Resource and property changes are indicated with these symbols:
  + Create
  ~ Modify

The deployment will update the following scope:

Scope: /subscriptions/.../resourceGroups/rg-lab12

  ~ Microsoft.Storage/storageAccounts/stlab12prodx7k2pq [2023-05-01]
    ~ tags.CostCenter: "cc-100"
```

That is what a reviewer should read: not the diff of a file, but the change to Azure.

## Step 5: Merge and approve

Merge the pull request. The `deploy` job starts, stops at **Waiting for review**, and runs once you approve
it. Then check the result:

```powershell
./test.ps1 -GitHubOwner your-user -Repository infra-demo -ResourceGroupName rg-lab12
```

## Step 6: Clean up

```powershell
./cleanup.ps1 -GitHubOwner your-user -Repository infra-demo -ResourceGroupName rg-lab12
```

Delete the repository variables and the environment in GitHub, or the whole demo repository.

<details>
<summary>Why does the preview job not run on pull requests from forks?</summary>

GitHub does not issue OIDC tokens with `id-token: write` to workflows triggered from forks, so an outsider
cannot use your federation to read your subscription. For contributions from forks, run the preview after
a maintainer has reviewed the code, for example with a label-triggered workflow.
</details>

## Going further

- Split the identity in two: a **plan** identity for pull requests with read access plus what-if, and a
  **deploy** identity for the environment, each with its own app registration.
- Add a `dev` environment and job that deploys automatically, and keep approvals for production only.
- Run the same pipeline against the policy baseline from [Lab 10](../10-policy-baseline) at management group
  scope, with `az deployment mg what-if`.
