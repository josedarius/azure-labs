# Lab 13: Terraform on Azure, state, backends and providers
# Author: Darius James · https://cloudwithdarius.de

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  # Partial configuration: the storage account, container and key come from
  # backend.hcl, which bootstrap-state.ps1 writes. Nothing environment-specific
  # lives in the code, and no access key is ever used: state is read and written
  # with your Entra ID identity.
  backend "azurerm" {
    use_azuread_auth = true
  }
}

provider "azurerm" {
  features {}

  # The subscription comes from ARM_SUBSCRIPTION_ID, set by deploy.ps1 or the pipeline.
  # Data plane calls to storage use Entra ID too, never shared keys.
  storage_use_azuread = true
}
