# Lab 05: Hunting orphaned resources

**Level:** Beginner · **Time:** about 30 minutes · **Cost:** a few cents an hour while it runs

Every Azure estate collects leftovers. A VM is deleted but its disk stays. A load balancer is removed
but its public IP keeps billing. A test network interface sits in a subnet for two years. None of
them do anything, and all of them cost money or clutter every review.

In this lab you create those leftovers on purpose, find them with Azure Resource Graph, review them,
and remove them safely. Then you can run the same queries on a real estate with confidence.

Read alongside: [Tagging that survives contact with real teams](https://cloudwithdarius.de/blog/tagging-that-survives-real-teams/)

## What you will build

| Resource | State | Should the query find it? |
| --- | --- | --- |
| `disk-<prefix>-orphan` | Managed disk, not attached to any VM | Yes |
| `pip-<prefix>-orphan` | Public IP, not associated with anything | Yes |
| `nic-<prefix>-orphan` | Network interface without a VM | Yes |
| `nsg-<prefix>-orphan` | NSG without a subnet or NIC | Yes |
| `nsg-<prefix>-inuse` | NSG attached to the lab subnet | No |
| `pip-<prefix>-inuse` | Public IP attached to a NAT gateway | No |

The in-use resources matter as much as the orphans. A query that flags things in use is worse than
no query at all, because people stop trusting it.

## What you will learn

- How to recognise each kind of orphan from its properties
- How to query a whole estate in seconds with Azure Resource Graph
- Why deleting has an order: some resources cannot go until others are gone
- How to remove things safely with `-WhatIf` and per-item confirmation

## Step 1: Deploy the leftovers

```powershell
./deploy.ps1 -ResourceGroupName rg-lab05 -Location westeurope -Prefix lab05
```

## Step 2: Find them

```powershell
./find-orphans.ps1 -ResourceGroupName rg-lab05
```

```text
name              type
----              ----
disk-lab05-orphan microsoft.compute/disks
pip-lab05-orphan  microsoft.network/publicipaddresses
nic-lab05-orphan  microsoft.network/networkinterfaces
nsg-lab05-orphan  microsoft.network/networksecuritygroups

PASS: found all 4 orphans, and nothing that is in use.
```

Resource Graph is eventually consistent. If something is missing right after the deployment, wait a
minute and run it again.

Open `find-orphans.ps1` and read the query. Each line is one rule:

| Resource | Orphaned when |
| --- | --- |
| Disk | `diskState` is `Unattached` |
| Public IP | no `ipConfiguration` and no `natGateway` |
| Network interface | no `virtualMachine` and no `privateEndpoint` |
| NSG | no `networkInterfaces` and no `subnets` |

The NIC rule shows why care matters. A Private Endpoint has a network interface with no virtual
machine. Without the `privateEndpoint` check, every Private Endpoint in the estate would be reported
as an orphan, and someone would delete one.

## Step 3: Review, then remove

Always look before you delete:

```powershell
./remove-orphans.ps1 -ResourceGroupName rg-lab05 -WhatIf
```

The NIC comes first in the list. A network interface can hold a reference to an NSG or a public
IP, and Azure will not delete those while something still points at them. Removing in the right
order avoids half-finished clean-ups.

When you are happy, run it for real. It asks for confirmation for every resource:

```powershell
./remove-orphans.ps1 -ResourceGroupName rg-lab05
```

Run `find-orphans.ps1` once more. It should find nothing now.

## Step 4: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab05
```

## On a real estate

- Run [`Get-OrphanedResource.ps1`](https://github.com/josedarius/azure-toolkit/blob/main/powershell/finops/Get-OrphanedResource.ps1)
  from the toolkit. It uses the same rules across every subscription you can read.
- Never bulk-delete the results. Send the list to the owners first, using the `Owner` tag, and give
  them a deadline.
- Snapshot a disk before you delete it if there is any doubt. A snapshot of an unused disk costs
  far less than the disk, and far less than explaining a lost database.
- Schedule the query monthly. Orphans come back as long as people delete VMs.
