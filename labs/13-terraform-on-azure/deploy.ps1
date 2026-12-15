<#
.SYNOPSIS
    Runs terraform init, plan and apply for Lab 13, with the state in Azure.

.DESCRIPTION
    Writes the variable values to infra/lab.auto.tfvars.json, initialises Terraform against
    the backend from bootstrap-state.ps1, saves a plan, shows it, and applies exactly that
    plan after you confirm.

    Terraform signs in with the Azure CLI on your machine. The subscription is taken from
    your Az PowerShell context and passed as ARM_SUBSCRIPTION_ID, so both tools target the
    same place.

.PARAMETER Prefix
    Prefix used by bootstrap-state.ps1.

.PARAMETER Location
    Region for the resources.

.PARAMETER Environment
    dev, test or prod.

.PARAMETER Owner
    Value for the Owner tag.

.PARAMETER AutoApprove
    Apply the saved plan without asking.

.EXAMPLE
    ./deploy.ps1 -Prefix lab13 -Location westeurope -Owner you@example.com

.NOTES
    Author: Darius James
    Needs Terraform 1.6 or later, the Azure CLI (signed in with az login), Az.Accounts,
    Contributor on the subscription and Storage Blob Data Contributor on the state account.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [ValidateSet('dev', 'test', 'prod')]
    [string] $Environment = 'dev',

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Owner,

    [switch] $AutoApprove
)

$ErrorActionPreference = 'Stop'

foreach ($tool in 'terraform', 'az') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool not found on PATH." }
}
$context = Get-AzContext
if (-not $context) { throw 'Not signed in. Run Connect-AzAccount first.' }

$infra = Join-Path $PSScriptRoot 'infra'
if (-not (Test-Path (Join-Path $infra 'backend.hcl'))) {
    throw 'infra/backend.hcl not found. Run bootstrap-state.ps1 first.'
}

$env:ARM_SUBSCRIPTION_ID = $context.Subscription.Id

@{
    prefix      = $Prefix
    environment = $Environment
    location    = $Location
    tags        = @{ Owner = $Owner }
} | ConvertTo-Json -Depth 3 | Set-Content -Path (Join-Path $infra 'lab.auto.tfvars.json') -Encoding utf8

function Invoke-Terraform {
    param([Parameter(ValueFromRemainingArguments)] [string[]] $Arguments)
    & terraform "-chdir=$infra" @Arguments
    if ($LASTEXITCODE -ne 0) { throw "terraform $($Arguments[0]) failed with exit code $LASTEXITCODE." }
}

Invoke-Terraform init -input=false -reconfigure -backend-config=backend.hcl
Invoke-Terraform plan -input=false -out=tfplan

if (-not $AutoApprove -and -not $PSCmdlet.ShouldContinue('Apply this plan?', 'Lab 13')) {
    Write-Host 'Nothing applied. The saved plan is in infra/tfplan.'
    return
}

if ($PSCmdlet.ShouldProcess($context.Subscription.Name, 'terraform apply')) {
    Invoke-Terraform apply -input=false tfplan
    Write-Host "`nApplied. State is in Azure, not on this machine." -ForegroundColor Green
    Write-Host 'Next: ./test.ps1'
}
