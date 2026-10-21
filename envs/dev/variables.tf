# =============================
# Common
# =============================
variable "project" {
  description = "Project name (naming: <project>-<env>-<resource>)"
  type        = string
}

variable "env" {
  description = "Environment name"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "japaneast"
}

# =============================
# Network
# =============================
variable "vnet_cidr" {
  description = "VNet address space"
  type        = string
}

variable "appgw_subnet_cidr" {
  description = "Application Gateway dedicated subnet CIDR"
  type        = string
}

variable "backend_subnet_cidr" {
  description = "Backend subnet CIDR (VM01 / VM02)"
  type        = string
}

# =============================
# Compute
# =============================
variable "vm_count" {
  description = "Number of backend VMs. When vm_zones is set, vm_count must not exceed length(vm_zones) so that each VM is placed in a different zone."
  type        = number
  default     = 2

  validation {
    condition     = var.vm_count == floor(var.vm_count) && var.vm_count >= 1 && var.vm_count <= 3
    error_message = "vm_count must be an integer between 1 and 3 (one VM per Availability Zone at most)."
  }
}

variable "vm_size" {
  description = "Backend VM size (Azure B-series). Confirm availability and price in Japan East before plan/apply."
  type        = string
}

variable "vm_zones" {
  description = "Availability Zones for backend VMs. VMs are assigned in order (VM01 -> zones[0], VM02 -> zones[1], ...). Empty list = no zone."
  type        = list(string)

  validation {
    condition     = alltrue([for z in var.vm_zones : contains(["1", "2", "3"], z)])
    error_message = "vm_zones must contain only \"1\", \"2\" or \"3\"."
  }

  validation {
    condition     = length(distinct(var.vm_zones)) == length(var.vm_zones)
    error_message = "vm_zones must not contain duplicate zones (each VM must be placed in a different zone)."
  }
}

variable "vm_image" {
  description = "Backend VM OS image"
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = string
  })
  default = {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

variable "admin_username" {
  description = "Backend VM admin username"
  type        = string
  default     = "azureuser"
}

variable "admin_ssh_public_key" {
  description = "SSH public key for backend VM admin user (password authentication is disabled)"
  type        = string
}

# =============================
# Application Gateway
# =============================
variable "appgw_capacity" {
  description = "Application Gateway instance count"
  type        = number
  default     = 1
}

variable "appgw_zones" {
  description = "Availability Zones for Application Gateway and its Public IP. Empty list = no zone."
  type        = list(string)

  validation {
    condition     = alltrue([for z in var.appgw_zones : contains(["1", "2", "3"], z)])
    error_message = "appgw_zones must contain only \"1\", \"2\" or \"3\"."
  }

  validation {
    condition     = length(distinct(var.appgw_zones)) == length(var.appgw_zones)
    error_message = "appgw_zones must not contain duplicate zones."
  }
}

# =============================
# Monitoring
# =============================
variable "alert_emails" {
  description = "Email addresses notified by Action Group"
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0
    error_message = "At least one alert email is required."
  }
}

variable "log_retention_days" {
  description = "Log retention days for collected Syslog"
  type        = number
  default     = 7
}

variable "error_patterns" {
  description = "Error patterns detected in Syslog by KQL (case-insensitive). Each pattern must be unique after normalization to an alert name key (lowercase, non-alphanumeric -> '-')."
  type        = list(string)
  default     = ["error", "exception"]
}

variable "cpu_threshold" {
  description = "VM CPU alert threshold (%)"
  type        = number
  default     = 80
}

variable "appgw_response_5xx_threshold" {
  description = "Threshold per minute of 5xx responses returned to clients via Application Gateway (metric: ResponseStatus)"
  type        = number
  default     = 10
}

variable "backend_response_5xx_threshold" {
  description = "Threshold per minute of 5xx responses returned by backends to Application Gateway (metric: BackendResponseStatus)"
  type        = number
  default     = 10
}

variable "unhealthy_host_threshold" {
  description = "Unhealthy backend host count threshold"
  type        = number
  default     = 1
}
