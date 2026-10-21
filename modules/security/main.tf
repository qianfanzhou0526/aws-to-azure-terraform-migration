# Application Gateway 側と Backend 側で NSG の責務を分離し、それぞれ Subnet に関連付ける。

# =============================
# Application Gateway NSG
# =============================
resource "azurerm_network_security_group" "appgw" {
  name                = "${var.name_prefix}-appgw-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# 設計: Internet -> Application Gateway TCP/80 Allow（HTTP受付）
resource "azurerm_network_security_rule" "appgw_allow_http_inbound" {
  name                        = "Allow-Internet-HTTP-Inbound"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = tostring(var.http_port)
  source_address_prefix       = "Internet"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.appgw.name
}

# Azure 固有必須ルール（反映候補・実行前レビューで最終確認）:
# Application Gateway v2 の管理通信（GatewayManager -> TCP 65200-65535）を許可する。
# AzureLoadBalancer からの Inbound および Internet への Outbound は NSG 既定ルールで許可されるため追加しない。
resource "azurerm_network_security_rule" "appgw_allow_gateway_manager_inbound" {
  name                        = "Allow-GatewayManager-Inbound"
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "65200-65535"
  source_address_prefix       = "GatewayManager"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.appgw.name
}

resource "azurerm_subnet_network_security_group_association" "appgw" {
  subnet_id                 = var.appgw_subnet_id
  network_security_group_id = azurerm_network_security_group.appgw.id

  # Azure 必須ルールを含めた状態で関連付ける
  depends_on = [
    azurerm_network_security_rule.appgw_allow_http_inbound,
    azurerm_network_security_rule.appgw_allow_gateway_manager_inbound,
  ]
}

# =============================
# Backend NSG
# =============================
resource "azurerm_network_security_group" "backend" {
  name                = "${var.name_prefix}-backend-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# 設計: Application Gateway Subnet -> Backend VM TCP/80 Allow（AppGWからの転送のみ許可）
resource "azurerm_network_security_rule" "backend_allow_appgw_http_inbound" {
  name                        = "Allow-AppGW-HTTP-Inbound"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = tostring(var.http_port)
  source_address_prefix       = var.appgw_subnet_cidr
  destination_address_prefix  = var.backend_subnet_cidr
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.backend.name
}

# 設計: Internet -> Backend VM TCP/80 Deny（直接公開を防止）
resource "azurerm_network_security_rule" "backend_deny_internet_http_inbound" {
  name                        = "Deny-Internet-HTTP-Inbound"
  priority                    = 200
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = tostring(var.http_port)
  source_address_prefix       = "Internet"
  destination_address_prefix  = var.backend_subnet_cidr
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.backend.name
}

# 設計: Internet -> Backend VM TCP/22 Deny（InternetからのSSH直接接続を禁止）
resource "azurerm_network_security_rule" "backend_deny_internet_ssh_inbound" {
  name                        = "Deny-Internet-SSH-Inbound"
  priority                    = 210
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = tostring(var.ssh_port)
  source_address_prefix       = "Internet"
  destination_address_prefix  = var.backend_subnet_cidr
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.backend.name
}

# NSG 既定ルール AllowVNetInBound（65000）により AppGW 以外の VNet 内リソースから
# Backend への通信が許可されるため、それより高い優先度で VNet 内 Inbound を明示的に拒否する。
# Azure Load Balancer 正常性プローブ（168.63.129.16）は VirtualNetwork タグに含まれる可能性があるため、
# 既定ルール AllowAzureLoadBalancerInBound と同等の許可を Deny より前に明示して維持する。
resource "azurerm_network_security_rule" "backend_allow_azure_load_balancer_inbound" {
  name                        = "Allow-AzureLoadBalancer-Inbound"
  priority                    = 4000
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "AzureLoadBalancer"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.backend.name
}

# 設計: Backend へのアプリケーション通信は Application Gateway からの転送（priority 100）のみ許可する
resource "azurerm_network_security_rule" "backend_deny_vnet_inbound" {
  name                        = "Deny-VNet-Inbound"
  priority                    = 4096
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "VirtualNetwork"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.backend.name
}

resource "azurerm_subnet_network_security_group_association" "backend" {
  subnet_id                 = var.backend_subnet_id
  network_security_group_id = azurerm_network_security_group.backend.id

  # VNet 内 Inbound 拒否を含めた状態で関連付ける
  depends_on = [
    azurerm_network_security_rule.backend_allow_appgw_http_inbound,
    azurerm_network_security_rule.backend_deny_internet_http_inbound,
    azurerm_network_security_rule.backend_deny_internet_ssh_inbound,
    azurerm_network_security_rule.backend_allow_azure_load_balancer_inbound,
    azurerm_network_security_rule.backend_deny_vnet_inbound,
  ]
}
