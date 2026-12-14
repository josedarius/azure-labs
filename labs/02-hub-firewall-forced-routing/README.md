# Lab 02: Azure Firewall in the hub, with forced routing

**Level:** Intermediate · **Time:** about 60 minutes (20 of them waiting for the firewall) · **Cost:** moderate, clean up the same day

Lab 01 gave the spokes central DNS. This lab gives them central inspection. You put Azure Firewall
in the hub, send every packet leaving a spoke to it with a route table, and write a firewall policy
that allows only what you list. Then you prove all three things that matter: traffic leaves through
the firewall, anything not allowed is blocked, and spokes can only talk to each other through the hub.

Read alongside: [Hub-spoke vs Virtual WAN: how I actually decide](https://cloudwithdarius.de/blog/hub-spoke-vs-virtual-wan/)

## What you will build

```text
                 ┌───────────────────────────── Hub VNet ─────────────────────────────┐
                 │  AzureFirewallSubnet            Azure Firewall (Basic) + policy     │
                 │  AzureFirewallManagementSubnet  management traffic for Basic tier   │
                 └──────────────┬──────────────────────────────────────┬──────────────┘
                     peering    │                                      │   peering
          ┌─────────────────────┴───────┐                  ┌───────────┴─────────────────┐
          │ Spoke 1   rt: 0.0.0.0/0 → FW │  ◄── via FW ──►  │ Spoke 2   rt: 0.0.0.0/0 → FW │
          │ vm-1 (no public IP)          │                  │ vm-2 (no public IP)          │
          └──────────────────────────────┘                  └──────────────────────────────┘
```

The two spokes are **not** peered with each other. The only path between them is through the hub,
and the route table sends that path to the firewall.

## What you will learn

- How a route table with a default route forces spoke traffic through a network virtual appliance
- Why spoke-to-spoke traffic in hub-spoke does not work until you route it, and why that is a good thing
- The difference between network rules (IP and port) and application rules (FQDNs) in a firewall policy
- How to check egress, filtering and east-west paths from inside a VNet with no inbound access

## Before you start

Same as lab 01: a subscription where you can create resource groups, PowerShell 7 with the Az
modules, the Bicep CLI, and an SSH key pair.

## Step 1: Deploy

```powershell
./deploy.ps1 `
    -ResourceGroupName rg-lab02 `
    -Location westeurope `
    -Prefix lab02 `
    -AdminUsername labadmin `
    -SshPublicKeyPath ~/.ssh/id_ed25519.pub `
    -Tag @{ Environment = 'lab'; Owner = '<your email>' }
```

The firewall takes 10 to 15 minutes. While you wait, read `main.bicep` and find:

1. **The route table.** One route, `0.0.0.0/0` to the firewall's private IP, read straight from the
   firewall resource. `disableBgpRoutePropagation` is on, so routes learned from a gateway cannot
   sneak around the firewall.
2. **The rule collection group.** A network rule collection for SSH and ICMP between the spokes, and
   an application rule collection with the list of allowed internet destinations.
3. **`allowedFqdns`.** A parameter, so you can change what the spokes may reach without touching
   the template.

## Step 2: Test

```powershell
./test.ps1 -ResourceGroupName rg-lab02
```

```text
Check                     Expected          Actual   Pass
-----                     --------          ------   ----
Egress through firewall   20.xx.xx.xx       20.xx.xx.xx  True
Non-allowed site blocked  no HTTP 2xx/3xx   000      True
Spoke-to-spoke SSH        open              open     True
```

- **Egress:** the VM has no public IP, yet it reaches the internet, and the site it calls sees the
  firewall's public IP. That proves the route table works.
- **Filtering:** a site that is not on the list gets nothing back. Azure Firewall drops it.
- **East-west:** vm-1 reaches SSH on vm-2 in a different spoke, even though the spokes are not peered.
  The packet goes spoke 1, hub, firewall, hub, spoke 2.

## Step 3: Explore the logs

In the portal, open the firewall policy and look at the rule hits, or connect the firewall's
diagnostic settings to a Log Analytics workspace and run:

```kusto
AZFWApplicationRule
| where TimeGenerated > ago(1h)
| project TimeGenerated, SourceIp, Fqdn, Action, Rule
| order by TimeGenerated desc
```

You should see the allowed call to `api.ipify.org` and the denied one to the blocked site. If you
skip diagnostics, these logs do not exist, which is a mistake worth making in a lab rather than in
an incident.

## Step 4: Break it on purpose

**Break 1: remove the route table from spoke 2.**
Open the spoke 2 VNet, select `snet-workload`, set **Route table** to **None** and save. Run the
test again. Spoke-to-spoke SSH now fails. vm-1 still sends its traffic to the firewall, and the
firewall still delivers it to vm-2, but vm-2 has no route back: the spokes are not peered, and
without the route table its replies to spoke 1 head for the internet and are lost. Half-working
connections like this, where one direction is routed and the other is not, are some of the most
time-consuming problems to debug in real networks. Now you have seen one.

**Break 2: remove a destination from the allow list.**
Redeploy with `allowedFqdns` without `api.ipify.org`. The egress check now fails, because the
firewall denies by default. In production, every new external dependency needs a rule, which is the
point of central inspection and the reason the rule list belongs in code.

Put each change back before moving on.

## Step 5: Clean up

```powershell
./cleanup.ps1 -ResourceGroupName rg-lab02
```

Azure Firewall is billed by the hour, even when idle. Do not leave this running overnight.

## Going further

- Combine labs 01 and 02: enable **DNS proxy** on a Standard tier firewall and point the spokes at the
  firewall for DNS, so FQDN-based network rules resolve the same way as the clients.
- Add a third spoke and confirm that one rule collection covers it with no route changes beyond
  attaching the same route table.
- On a Standard tier firewall, try **FQDN tags** such as `WindowsUpdate` instead of listing update
  hosts one by one.
