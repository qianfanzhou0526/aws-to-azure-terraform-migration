output "id" {
  description = "Application Gateway ID"
  value       = azurerm_application_gateway.this.id
}

output "name" {
  description = "Application Gateway name"
  value       = azurerm_application_gateway.this.name
}

output "public_ip_address" {
  description = "Frontend Public IP address"
  value       = azurerm_public_ip.this.ip_address
}

output "frontend_ip_configuration_name" {
  description = "Frontend IP configuration name"
  value       = local.frontend_ip_configuration_name
}

output "backend_address_pool_id" {
  description = "Backend Address Pool ID"
  value       = one([for pool in azurerm_application_gateway.this.backend_address_pool : pool.id if pool.name == local.backend_address_pool_name])
}
