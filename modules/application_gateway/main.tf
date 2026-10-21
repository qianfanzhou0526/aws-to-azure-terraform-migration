locals {
  gateway_ip_configuration_name  = "${var.name_prefix}-agw-gwipc"
  frontend_ip_configuration_name = "${var.name_prefix}-agw-feip"
  frontend_port_name             = "${var.name_prefix}-agw-feport-http"
  backend_address_pool_name      = "${var.name_prefix}-agw-bepool"
  backend_http_settings_name     = "${var.name_prefix}-agw-be-http"
  probe_name                     = "${var.name_prefix}-agw-probe-http"
  http_listener_name             = "${var.name_prefix}-agw-listener-http"
  request_routing_rule_name      = "${var.name_prefix}-agw-rule-http"

  zones = length(var.zones) > 0 ? var.zones : null
}

# =============================
# Public Frontend IP
# =============================
resource "azurerm_public_ip" "this" {
  name                = "${var.name_prefix}-agw-pip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = local.zones
  tags                = var.tags
}

# =============================
# Application Gateway (Standard_v2 / HTTP:80)
# =============================
resource "azurerm_application_gateway" "this" {
  name                = "${var.name_prefix}-agw"
  location            = var.location
  resource_group_name = var.resource_group_name
  zones               = local.zones
  tags                = var.tags

  sku {
    name     = "Standard_v2"
    tier     = "Standard_v2"
    capacity = var.capacity
  }

  gateway_ip_configuration {
    name      = local.gateway_ip_configuration_name
    subnet_id = var.subnet_id
  }

  frontend_ip_configuration {
    name                 = local.frontend_ip_configuration_name
    public_ip_address_id = azurerm_public_ip.this.id
  }

  frontend_port {
    name = local.frontend_port_name
    port = var.frontend_port
  }

  backend_address_pool {
    name = local.backend_address_pool_name
  }

  # Health Check: Backend VM の HTTP 応答で正常性を確認する
  probe {
    name                = local.probe_name
    protocol            = "Http"
    host                = "127.0.0.1"
    path                = var.probe_path
    interval            = var.probe_interval
    timeout             = var.probe_timeout
    unhealthy_threshold = var.probe_unhealthy_threshold

    match {
      status_code = ["200-399"]
    }
  }

  backend_http_settings {
    name                  = local.backend_http_settings_name
    protocol              = "Http"
    port                  = var.backend_port
    cookie_based_affinity = "Disabled"
    request_timeout       = 30
    probe_name            = local.probe_name
  }

  http_listener {
    name                           = local.http_listener_name
    frontend_ip_configuration_name = local.frontend_ip_configuration_name
    frontend_port_name             = local.frontend_port_name
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = local.request_routing_rule_name
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = local.http_listener_name
    backend_address_pool_name  = local.backend_address_pool_name
    backend_http_settings_name = local.backend_http_settings_name
  }

  # HTTPS Listener は対象外。旧 TLS ポリシーの既定値による作成エラーを避けるため、
  # サポート対象の Predefined Policy を明示する（HTTP 通信には影響しない）。
  ssl_policy {
    policy_type = "Predefined"
    policy_name = "AppGwSslPolicy20220101"
  }
}

# =============================
# Backend Pool Association (VM01 / VM02)
# =============================
resource "azurerm_network_interface_application_gateway_backend_address_pool_association" "this" {
  count = length(var.backend_nics)

  network_interface_id    = var.backend_nics[count.index].nic_id
  ip_configuration_name   = var.backend_nics[count.index].ip_configuration_name
  backend_address_pool_id = one([for pool in azurerm_application_gateway.this.backend_address_pool : pool.id if pool.name == local.backend_address_pool_name])
}
