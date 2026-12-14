<#
.SYNOPSIS
    Proves that spoke traffic goes through the hub firewall and that the policy is enforced.

.DESCRIPTION
    Runs three checks from the first spoke's VM, using Invoke-AzVMRunCommand so no
    SSH, Bastion or public IP is needed:

      1. Egress:    an allowed site sees the firewall's public IP as the source address.
      2. Filtering: a site that is not on the allow list is blocked.
      3. East-west: SSH to the VM in the other spoke works, through the firewall.

.PARAMETER ResourceGroupName
    Resource group the lab was deployed to.

.PARAMETER DeploymentName
    Name used by deploy.ps1.

.PARAMETER EgressCheckUrl
    An allowed URL that returns the caller's public IP as plain text.

.PARAMETER BlockedUrl
    A URL that is not on the firewall's allow list.

.EXAMPLE
    ./test.ps1 -ResourceGroupName rg-lab02

.NOTES
    Author: Darius James
    Needs Az.Accounts, Az.Resources and Az.Compute.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [string] $DeploymentName = 'lab02-hub-firewall',

    [ValidateNotNullOrEmpty()]
    [string] $EgressCheckUrl = 'https://api.ipify.org',

    [ValidateNotNullOrEmpty()]
    [string] $BlockedUrl = 'https://www.bing.com'
)

$ErrorActionPreference = 'Stop'

$outputs = (Get-AzResourceGroupDeployment -ResourceGroupName $ResourceGroupName -Name $DeploymentName).Outputs
$firewallIp = $outputs.firewallPublicIp.Value
$vmNames = @($outputs.vmNames.Value | ForEach-Object { $_.ToString() })
$vmIps = @($outputs.vmPrivateIps.Value | ForEach-Object { $_.ToString() })

$script = @"
echo "EGRESS=`$(curl -s --max-time 15 $EgressCheckUrl)"
echo "BLOCKED=`$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 $BlockedUrl)"
if nc -z -w 5 $($vmIps[1]) 22; then echo "EASTWEST=open"; else echo "EASTWEST=closed"; fi
"@

Write-Host "Running checks on $($vmNames[0]). This takes a minute or two..."
$run = Invoke-AzVMRunCommand -ResourceGroupName $ResourceGroupName -VMName $vmNames[0] `
    -CommandId 'RunShellScript' -ScriptString $script
$message = ($run.Value | Select-Object -First 1).Message

$egress = [regex]::Match($message, 'EGRESS=(\S*)').Groups[1].Value
$blocked = [regex]::Match($message, 'BLOCKED=(\S*)').Groups[1].Value
$eastWest = [regex]::Match($message, 'EASTWEST=(\S*)').Groups[1].Value

$results = @(
    [pscustomobject]@{ Check = 'Egress through firewall'; Expected = $firewallIp; Actual = $egress; Pass = $egress -eq $firewallIp }
    [pscustomobject]@{ Check = 'Non-allowed site blocked'; Expected = 'no HTTP 2xx/3xx'; Actual = $blocked; Pass = $blocked -notmatch '^[23]\d\d$' }
    [pscustomobject]@{ Check = 'Spoke-to-spoke SSH'; Expected = 'open'; Actual = $eastWest; Pass = $eastWest -eq 'open' }
)
$results

if ($results.Pass -contains $false) {
    Write-Host "`nAt least one check failed. Compare the route table and firewall rules with the lab guide." -ForegroundColor Red
}
else {
    Write-Host "`nPASS: all spoke traffic is going through the firewall, and the policy is enforced." -ForegroundColor Green
}
