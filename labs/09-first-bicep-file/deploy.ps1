<#
.SYNOPSIS
    Deploys Lab 09: previews the change with what-if, then deploys the Bicep file.

.DESCRIPTION
    Sets the environment variables that main.bicepparam reads, shows a what-if preview
    of what Azure is about to do, and deploys only when you confirm (or pass -Force).

    The same template and parameter file deploy dev, test and prod. Only the
    environment variables change, exactly as they would in a pipeline.

.PARAMETER ResourceGroupName
    Resource group for the lab. Created if it does not exist.

.PARAMETER Location
    Region of the resource group.

.PARAMETER Prefix
    Short prefix for resource names, 3 to 8 lowercase letters or digits.

.PARAMETER Environment
    dev, test or prod. prod gets zone-redundant storage.

.PARAMETER Owner
    Value for the Owner tag.

.PARAMETER Force
    Deploy without asking after the preview.

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab09 -Location westeurope -Prefix lab09 -Owner you@example.com

.EXAMPLE
    ./deploy.ps1 -ResourceGroupName rg-lab09 -Location westeurope -Prefix lab09 -Environment prod -Owner you@example.com -Force

.NOTES
    Author: Darius James
    Needs Az.Accounts and Az.Resources (Az 11 or later for .bicepparam files), the Bicep CLI,
    and Contributor on the resource group.
    Cost: one storage account, cents per month.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9]{3,8}$')]
    [string] $Prefix,

    [ValidateSet('dev', 'test', 'prod')]
    [string] $Environment = 'dev',

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $Owner,

    [switch] $Force
)

$ErrorActionPreference = 'Stop'

if (-not (Get-AzContext)) {
    throw 'Not signed in. Run Connect-AzAccount and select the subscription for the lab.'
}
if (-not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw 'Bicep CLI not found. Install it from https://aka.ms/bicep-install and try again.'
}

if (-not (Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue)) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, "Create resource group in $Location")) {
        New-AzResourceGroup -Name $ResourceGroupName -Location $Location | Out-Null
    }
}

# main.bicepparam reads these. Remember the old values so the session is left as it was.
$variables = @{ LAB_PREFIX = $Prefix; LAB_ENVIRONMENT = $Environment; LAB_OWNER = $Owner }
$previous = @{}
foreach ($name in $variables.Keys) {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name)
    [Environment]::SetEnvironmentVariable($name, $variables[$name])
}

try {
    $deployment = @{
        ResourceGroupName     = $ResourceGroupName
        TemplateFile          = Join-Path $PSScriptRoot 'main.bicep'
        TemplateParameterFile = Join-Path $PSScriptRoot 'main.bicepparam'
    }

    Write-Host "`nPreview (what-if) for $Environment in $ResourceGroupName" -ForegroundColor Cyan
    Get-AzResourceGroupDeploymentWhatIfResult @deployment | Out-Host

    if (-not $Force -and -not $PSCmdlet.ShouldContinue('Deploy these changes?', 'Lab 09')) {
        Write-Host 'Nothing deployed.'
        return
    }

    if ($PSCmdlet.ShouldProcess($ResourceGroupName, "Deploy Lab 09 ($Environment)")) {
        $result = New-AzResourceGroupDeployment @deployment -Name "lab09-$Environment"
        if ($result.ProvisioningState -ne 'Succeeded') {
            throw "Deployment finished with state $($result.ProvisioningState)."
        }
        Write-Host "`nDeployed $($result.Outputs.storageAccountName.Value)." -ForegroundColor Green
        Write-Host "Next: ./test.ps1 -ResourceGroupName $ResourceGroupName -Prefix $Prefix -Environment $Environment -Owner $Owner"
    }
}
finally {
    foreach ($name in $variables.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name])
    }
}
