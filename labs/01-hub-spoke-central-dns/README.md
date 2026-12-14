# Lab 01: Hub-spoke network with central DNS

**Level:** Intermediate · **Time:** about 45 minutes · **Cost:** low if you clean up the same day

In this lab you build a small version of the network design I use on most enterprise Azure
estates: a hub with central DNS, a spoke for workloads, and a storage account that can only be
reached through a Private Endpoint. Then you prove that name resolution works the way it should,
and break it on purpose to see what failure looks like.

Read alongside: [Private Endpoints and DNS at scale](https://cloudwithdarius.de/blog/private-endpoints-dns-at-scale/)

## What you will build

```text
                  ┌──────────────────────── Hub VNet ────────────────────────┐
                  │  DNS Private Resolver (inbound endpoint)                   │
                  │  privatelink.blob.core.windows.net  ← linked here only    │
                  └───────────────────────────┬───────────────────────────────┘
                                              │ VNet peering
                  ┌───────────────────────────┴──────── Spoke VNet ──────────┐
                  │  DNS servers = resolver inbound IP                        │
                  │  snet-workload:  test VM (no public IP)                   │
                  │  snet-endpoints: Private Endpoint → storage account (blob)│
                  └───────────────────────────────────────────────────────────┘
```

## What you will learn

- Why spokes point at a central resolver instead of using Azure's default DNS
- How a DNS zone group keeps Private Endpoint records up to date without anyone touching DNS
- How to test name resolution from inside a VNet without SSH, Bastion or a public IP
- What a broken setup looks like, so you recognise it in production

## Before you start

- An Azure subscription where you can create resource groups (Contributor is enough)
- PowerShell 7 with the Az modules: `Install-Module Az -Scope CurrentUser`
- The [Bicep CLI](https://learn.microsoft.com/azure/azure-resource-manager/bicep/install)
- An SSH key pair. If you do not have one: `ssh-keygen -t ed25519`

Sign in and pick the subscription you want to use:

```powershell
Connect-AzAccount
Set-AzContext -Subscription '<your subscription name or ID>'
```

## Step 1: Deploy

```powershell
./deploy.ps1 `
    -ResourceGroupName rg-lab01 `
    -Location westeurope `
    -Prefix lab01 `
    -AdminUsername labadmin `
    -SshPublicKeyPath ~/.ssh/id_ed25519.pub `
    -Tag @{ Environment = 'lab'; Owner = '<your email>' }
```

Use any region and names you like. The deployment takes about 5 minutes, most of it waiting
for the resolver.

While it runs, open `main.bicep` and find three things:

1. **`dhcpOptions.dnsServers` on the spoke.** The spoke's DNS server is the resolver's inbound IP,
   taken straight from the resolver resource. Nothing is typed in by hand.
2. **The zone link.** `privatelink.blob...` is linked to the hub only, never to the spoke.
3. **`privateDnsZoneGroups`.** This is what creates the A record for the storage account.

## Step 2: Test

```powershell
./test.ps1 -ResourceGroupName rg-lab01
```

You should see something like this:

```text
HostName      : lab01xxxxxxxxxxxx.blob.core.windows.net
InsideSpoke   : 10.10.1.4
OutsideAzure  : 20.xx.xx.xx
PrivateInside : True
PublicOutside : True

PASS: the spoke resolves the storage account to its Private Endpoint.
```

The same name gives two different answers. Inside the spoke you get the Private Endpoint's IP.
From your own machine you get the public IP, because your machine cannot see the private zone.
The storage account has public access disabled, so that public IP will refuse your requests.
This split view is exactly how Private Endpoints are meant to work.

## Step 3: Break it on purpose

This is the most useful part of the lab. Try each change, run `./test.ps1` again, and then put it back.

**Break 1: point the spoke back at Azure's default DNS.**
In the portal, open the spoke VNet, go to **DNS servers**, choose **Default (Azure-provided)** and
save. Restart the test VM so it picks up the change, then test again.

You will now see a public IP from inside the spoke. The zone is linked to the hub, and Azure's
default DNS only sees zones linked to the VNet asking the question. This is the most common
Private Endpoint failure I see in real environments.

**Break 2: remove the zone group.**
Open the Private Endpoint, go to **DNS configuration** and remove the zone configuration. Within
a minute the A record disappears from the private zone, and the spoke resolves publicly again.
This is what happens when teams create endpoints without the zone group and nobody adds the
record by hand.

## Step 4: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab01
```

Do not skip this. The resolver and the VM are billed by the hour.

## Going further

- Add an **outbound endpoint** and a **forwarding ruleset** so the spoke can resolve an
  on-premises domain.
- Add a second spoke and confirm it resolves the same storage account privately, with no extra
  DNS configuration.
- Replace the storage account with a Key Vault (`privatelink.vaultcore.azure.net`, group ID `vault`).
