output "resource_group_name" {
  description = "Resource Group name"
  value       = azurerm_resource_group.this.name
}

output "vnet_id" {
  description = "VNet ID"
  value       = azurerm_virtual_network.this.id
}

output "appgw_subnet_id" {
  description = "Application Gateway subnet ID"
  value       = azurerm_subnet.appgw.id
}

output "backend_subnet_id" {
  description = "Backend subnet ID"
  # NAT Gateway 関連付け後の Subnet ID を返し、VM 作成時点で Outbound 経路を利用可能にしておく
  # （依存: NAT Gateway - Public IP 関連付け -> Subnet - NAT Gateway 関連付け -> NIC / VM）
  value = azurerm_subnet_nat_gateway_association.backend.subnet_id
}

output "nat_gateway_public_ip" {
  description = "NAT Gateway Public IP address"
  value       = azurerm_public_ip.nat.ip_address

  depends_on = [azurerm_nat_gateway_public_ip_association.this]
}
