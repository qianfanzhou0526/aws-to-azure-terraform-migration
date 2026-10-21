output "resource_group_name" {
  description = "Resource Group name"
  value       = module.network.resource_group_name
}

output "vnet_id" {
  description = "VNet ID"
  value       = module.network.vnet_id
}

output "nat_gateway_public_ip" {
  description = "Outbound Public IP of backend VMs (via NAT Gateway)"
  value       = module.network.nat_gateway_public_ip
}

output "appgw_public_ip" {
  description = "Application Gateway frontend Public IP (HTTP/80 entry point)"
  value       = module.application_gateway.public_ip_address
}

output "backend_vm_names" {
  description = "Backend VM names"
  value       = module.compute.vm_names
}

output "backend_private_ips" {
  description = "Backend VM private IP addresses"
  value       = module.compute.private_ip_addresses
}

output "log_analytics_workspace_id" {
  description = "Log Analytics Workspace ID"
  value       = module.monitoring.log_analytics_workspace_id
}

output "action_group_id" {
  description = "Action Group ID"
  value       = module.monitoring.action_group_id
}

output "workbook_id" {
  description = "Azure Monitor Workbook ID"
  value       = module.monitoring.workbook_id
}
