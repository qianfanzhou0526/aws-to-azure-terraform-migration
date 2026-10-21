variable "name_prefix" {
  description = "Resource name prefix (<project>-<env>)"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "resource_group_name" {
  description = "Resource Group name"
  type        = string
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
}

variable "subnet_id" {
  description = "Backend subnet ID"
  type        = string
}

variable "vm_count" {
  description = "Number of backend VMs"
  type        = number
}

variable "vm_size" {
  description = "VM size (Azure B-series)"
  type        = string
}

variable "zones" {
  description = "Availability Zones assigned to VMs in order (one distinct zone per VM). Empty list = no zone."
  type        = list(string)

  validation {
    condition     = length(distinct(var.zones)) == length(var.zones)
    error_message = "zones must not contain duplicate zones."
  }
}

variable "image" {
  description = "OS image reference"
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = string
  })
}

variable "admin_username" {
  description = "Admin username"
  type        = string
}

variable "admin_ssh_public_key" {
  description = "SSH public key for admin user"
  type        = string
}

variable "os_disk_storage_account_type" {
  description = "OS disk storage account type"
  type        = string
  default     = "Standard_LRS"
}

variable "http_port" {
  description = "Port of the simple web server"
  type        = number
  default     = 80
}

variable "web_service_name" {
  description = "systemd service name / Syslog identifier of the simple web server"
  type        = string
  default     = "simple-web"
}
