output "vm_ids" {
  description = "Backend VM IDs"
  value       = azurerm_linux_virtual_machine.this[*].id
}

output "vm_names" {
  description = "Backend VM names"
  value       = azurerm_linux_virtual_machine.this[*].name
}

output "nic_ids" {
  description = "Backend NIC IDs"
  value       = azurerm_network_interface.this[*].id
}

output "private_ip_addresses" {
  description = "Backend VM private IP addresses"
  value       = azurerm_network_interface.this[*].private_ip_address
}

output "nics" {
  description = "Backend NIC information for Application Gateway Backend Pool association"
  value = [
    for nic in azurerm_network_interface.this : {
      nic_id                = nic.id
      ip_configuration_name = local.ip_configuration_name
    }
  ]
}
