# Lab 04: Spoke vending

**Level:** Intermediate · **Time:** about 30 minutes · **Cost:** practically free

Labs 01 to 03 built a hub, central DNS, a firewall and guardrails. None of that helps if every new
application team has to raise a ticket and wait two weeks for a network. Spoke vending fixes that:
a team describes what it needs in a small request file, and one deployment gives it a spoke that is
already peered, protected, tagged and ready to use.

Read alongside: [Azure from zero, part 3: your first virtual network, done properly](https://cloudwithdarius.de/blog/azure-from-zero-virtual-networks/)

## What you will build

```text
spokes.json  ──►  deploy.ps1  ──►  main.bicep (subscription scope)
                    │                 ├── rg-<prefix>-hub          vnet-<prefix>-hub
                    │                 ├── rg-orders-prod-network   vnet-orders-prod    ◄─ peered ─►  hub
                    │                 └── rg-payments-nonprod-...  vnet-payments-...   ◄─ peered ─►  hub
                    └── checks the request first: required fields, no overlapping ranges
```

Every vended spoke gets:

- its **own resource group**, tagged with Workload, Environment and Owner
- a **virtual network** with the subnets the team asked for
- a **network security group** on every subnet, with an explicit deny for inbound internet traffic
- **peering** to the hub, on both sides
- optionally, a **route table** to the hub firewall and **custom DNS** pointing at the hub resolver
- optionally, **Contributor** for the team's Entra ID group, scoped to its own resource group only

## What you will learn

- Why vending is a template plus a request, not a ticket
- How to deploy at subscription scope and create resources in several resource groups at once
- Why the hub-side peering must be its own module, and why it runs one at a time
- How to validate a request before deploying it

## Step 1: Write the request

Copy the example and change it:

```powershell
Copy-Item ./spokes.example.json ./spokes.json
```

```json
[
  {
    "workload": "orders",
    "environment": "prod",
    "owner": "team-orders@example.com",
    "addressPrefix": "10.40.0.0/24",
    "subnets": [
      { "name": "app", "addressPrefix": "10.40.0.0/26" },
      { "name": "data", "addressPrefix": "10.40.0.64/26" }
    ],
    "teamGroupObjectId": ""
  }
]
```

To try the access part, put the object ID of an Entra ID group in `teamGroupObjectId`. You will need
Owner or User Access Administrator on the subscription for that.

## Step 2: Deploy

```powershell
./deploy.ps1 -Location westeurope -Prefix lab04 -SpokesFile ./spokes.json
```

Before anything is deployed, the script checks that each request has the required fields and that
no range overlaps another spoke or the hub. Try it: change one spoke's `addressPrefix` to overlap
the hub, run the deploy again, and read the error. Catching that here takes a second. Catching it
after two networks have been peered and filled with workloads takes a readdressing project.

<details>
<summary>Already have a hub from labs 01 or 02?</summary>

Pass its resolver and firewall IPs, and every spoke picks them up:

```powershell
./deploy.ps1 -Location westeurope -Prefix lab04 -SpokesFile ./spokes.json `
    -DnsServer 10.0.0.4 -FirewallPrivateIp 10.0.0.4
```

Use the IPs from your own deployment outputs.
</details>

## Step 3: Test

```powershell
./test.ps1
```

```text
Spoke                 SpokeSide  HubSide    NsgMissing  TagsMissing  Pass
-----                 ---------  -------    ----------  -----------  ----
vnet-orders-prod      Connected  Connected                           True
vnet-payments-nonprod Connected  Connected                           True
```

## Step 4: Vend another spoke

This is the real test of a vending process. Add a third request to `spokes.json`, with a new range,
and run `deploy.ps1` again. The existing spokes are left as they are, and the new one appears,
peered and tagged. That is how it should feel for an application team.

## Step 5: Clean up

```powershell
./cleanup.ps1
```

## Going further

- Run the deployment from a pipeline triggered by a pull request that adds a request to `spokes.json`.
  The pull request is the ticket, and the review is the approval.
- Check every request against the whole estate, not just the file, with
  [`Find-OverlappingAddressSpace.ps1 -Candidate`](https://github.com/josedarius/azure-toolkit/blob/main/powershell/networking/Find-OverlappingAddressSpace.ps1).
- Extend vending to whole subscriptions. Creating subscriptions needs billing permissions, an
  Enterprise Agreement or Microsoft Customer Agreement, and the subscription alias API, so it is a
  platform-team job rather than a lab.
