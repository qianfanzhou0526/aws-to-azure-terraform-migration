# =============================
# Resource Group
# =============================
resource "azurerm_resource_group" "this" {
  name     = "${var.name_prefix}-rg"
  location = var.location
  tags     = var.tags
}

# =============================
# Virtual Network / Subnet
# =============================
# Azure の Subnet は Availability Zone に属さないため、AZ 単位ではなく用途別に分割する。
resource "azurerm_virtual_network" "this" {
  name                = "${var.name_prefix}-vnet"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = [var.vnet_cidr]
  tags                = var.tags
}

# Application Gateway 専用 Subnet
resource "azurerm_subnet" "appgw" {
  name                 = "${var.name_prefix}-appgw-snet"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.appgw_subnet_cidr]
}

# Backend VM 用 Subnet
resource "azurerm_subnet" "backend" {
  name                 = "${var.name_prefix}-backend-snet"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.backend_subnet_cidr]
}

# =============================
# NAT Gateway (Backend VM Outbound)
# =============================
# Backend VM は Public IP を持たないため、Azure Monitor / OS パッケージ取得等の
# Outbound 通信は NAT Gateway 経由とする。
resource "azurerm_public_ip" "nat" {
  name                = "${var.name_prefix}-natgw-pip"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway" "this" {
  name                = "${var.name_prefix}-natgw"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku_name            = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  nat_gateway_id       = azurerm_nat_gateway.this.id
  public_ip_address_id = azurerm_public_ip.nat.id
}

# Public IP 関連付け済みの NAT Gateway を参照し、Outbound 経路が成立した状態で Subnet に関連付ける
resource "azurerm_subnet_nat_gateway_association" "backend" {
  subnet_id      = azurerm_subnet.backend.id
  nat_gateway_id = azurerm_nat_gateway_public_ip_association.this.nat_gateway_id
}
