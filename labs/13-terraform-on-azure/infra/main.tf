locals {
  name = "${var.prefix}-${var.environment}"
  tags = merge(var.tags, {
    Environment = var.environment
    ManagedBy   = "Terraform"
  })

  # Carve subnets out of the address space in a stable order, so adding a subnet
  # at the end never renumbers the existing ones.
  subnet_names = sort(keys(var.subnets))
  subnet_cidrs = cidrsubnets(var.address_space, [for n in local.subnet_names : var.subnets[n]]...)
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name}-tf"
  location = var.location
  tags     = local.tags
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${local.name}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  address_space       = [var.address_space]
  tags                = local.tags
}

resource "azurerm_network_security_group" "this" {
  for_each = var.subnets

  name                = "nsg-${local.name}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = local.tags
}

resource "azurerm_subnet" "this" {
  for_each = var.subnets

  name                 = "snet-${each.key}"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [local.subnet_cidrs[index(local.subnet_names, each.key)]]
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = var.subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}
