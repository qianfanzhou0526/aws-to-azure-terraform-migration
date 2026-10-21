output "appgw_nsg_id" {
  description = "Application Gateway NSG ID"
  value       = azurerm_network_security_group.appgw.id

  depends_on = [azurerm_subnet_network_security_group_association.appgw]
}

# Application Gateway は NSG（Azure 必須ルールを含む）関連付け後の Subnet ID を参照して作成する
output "appgw_subnet_id" {
  description = "Application Gateway subnet ID (available after NSG association)"
  value       = azurerm_subnet_network_security_group_association.appgw.subnet_id
}

output "backend_nsg_id" {
  description = "Backend NSG ID"
  value       = azurerm_network_security_group.backend.id

  depends_on = [azurerm_subnet_network_security_group_association.backend]
}

# Backend NIC は NAT Gateway および NSG 関連付け後の Subnet ID を参照して作成する
output "backend_subnet_id" {
  description = "Backend subnet ID (available after NAT Gateway and NSG associations)"
  value       = azurerm_subnet_network_security_group_association.backend.subnet_id
}
