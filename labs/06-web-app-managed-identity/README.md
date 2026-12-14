# Lab 06: A web app with no secrets

**Level:** Beginner · **Time:** about 40 minutes · **Cost:** a few cents an hour while it runs (B1 App Service plan)

Most web apps that use Azure Storage still carry a connection string with an account key in it.
It sits in app settings, gets copied into a pipeline variable, ends up in a developer's notes, and
works for anyone who finds it. In this lab you build the alternative: a Python web app that reads a
blob using its **managed identity**, from a storage account where **keys are switched off entirely**.

Read alongside: [Azure from zero, part 5: a web app with no secrets](https://cloudwithdarius.de/blog/azure-from-zero-web-app-no-secrets/)

## What you will build

```text
  Browser ──► App Service (Python, system-assigned managed identity)
                 │  DefaultAzureCredential → Entra ID token
                 ▼
              Storage account (shared key access: OFF)
                 └── content/message.txt
                     ▲
                     └── role: Storage Blob Data Reader, for the web app only
```

## What you will learn

- How a managed identity replaces a connection string, end to end
- The difference between control-plane roles (Owner, Contributor) and data roles (Storage Blob Data Reader)
- Why Owner on a storage account cannot read its data once keys are off
- What happens to your app when its role is removed

## Before you start

- Owner or User Access Administrator on a subscription or resource group, because the lab creates role assignments
- PowerShell 7 with the Az modules, and the Bicep CLI

## Step 1: Deploy

```powershell
./deploy.ps1 -ResourceGroupName rg-lab06 -Location westeurope -Prefix lab06
```

The script deploys the infrastructure, uploads the app code from `./app` (App Service installs the
Python packages itself), and uploads the test blob with your own Entra ID sign-in.

Notice the last step. You are probably Owner on the subscription, yet the template has to give you
**Storage Blob Data Contributor** before you can upload a single file. Owner is a control-plane
role: it manages the storage account, not the data inside it. With keys switched off, there is no
back door.

## Step 2: Look at the code

Open `app/app.py`. This is the whole of the authentication:

```python
client = BlobServiceClient(account_url=account_url, credential=DefaultAzureCredential())
```

No key, no connection string, no secret. On App Service, `DefaultAzureCredential` finds the managed
identity. On your laptop it would use your Azure CLI or Visual Studio Code sign-in instead, so the
same code runs in both places.

The account URL, container and blob name come from app settings, set by the Bicep template.

## Step 3: Test

```powershell
./test.ps1 -ResourceGroupName rg-lab06
```

```text
Check                     Result                                 Pass
-----                     ------                                 ----
Web app reads the blob    Hello from a web app with no secrets.  True
No keys in app settings   0 found                                True
Account key rejected      rejected                               True
```

The first request after deployment can take a minute or two while App Service starts the app. The
script waits for it.

## Step 4: Break it on purpose

**Break 1: take the role away.**

```powershell
$app = Get-AzWebApp -ResourceGroupName rg-lab06 | Select-Object -First 1
$storage = Get-AzStorageAccount -ResourceGroupName rg-lab06 | Select-Object -First 1
Remove-AzRoleAssignment -ObjectId $app.Identity.PrincipalId `
    -RoleDefinitionName 'Storage Blob Data Reader' -Scope $storage.Id
```

Wait a few minutes and open the web app's URL. It now returns a 403 with
`AuthorizationPermissionMismatch`. The identity still exists and still gets a token, but it is no
longer allowed to read. Access is a role assignment, and nothing else.

Put it back by running `./deploy.ps1` again with the same parameters.

**Break 2: try the key anyway.** The test already does this, but try it yourself:

```powershell
$key = (Get-AzStorageAccountKey -ResourceGroupName rg-lab06 -Name $storage.StorageAccountName)[0].Value
$ctx = New-AzStorageContext -StorageAccountName $storage.StorageAccountName -StorageAccountKey $key
Get-AzStorageBlob -Context $ctx -Container content
```

You can still read the key from the control plane, but the data plane refuses it. A leaked key is
worthless.

## Step 5: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab06
```

## Going further

- Put the storage account behind a Private Endpoint and give the web app VNet integration, using
  the design from [lab 01](../01-hub-spoke-central-dns).
- Use a **user-assigned** identity instead, so several apps can share one identity and its roles
  survive the app being recreated.
- Add a Key Vault for the secrets you genuinely cannot avoid, such as a third-party API key, and read
  it with the same managed identity.
