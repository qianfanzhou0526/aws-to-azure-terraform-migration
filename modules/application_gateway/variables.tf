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
  description = "Application Gateway dedicated subnet ID"
  type        = string
}

variable "capacity" {
  description = "Application Gateway instance count"
  type        = number
}

variable "zones" {
  description = "Availability Zones for Application Gateway and its Public IP. Empty list = no zone."
  type        = list(string)
}

variable "backend_nics" {
  description = "Backend VM NIC information registered to the Backend Pool"
  type = list(object({
    nic_id                = string
    ip_configuration_name = string
  }))
}

variable "frontend_port" {
  description = "Listener port (HTTP)"
  type        = number
  default     = 80
}

variable "backend_port" {
  description = "Backend HTTP setting port"
  type        = number
  default     = 80
}

variable "probe_path" {
  description = "Health probe path"
  type        = string
  default     = "/"
}

variable "probe_interval" {
  description = "Health probe interval (seconds)"
  type        = number
  default     = 30
}

variable "probe_timeout" {
  description = "Health probe timeout (seconds)"
  type        = number
  default     = 30
}

variable "probe_unhealthy_threshold" {
  description = "Health probe unhealthy threshold"
  type        = number
  default     = 3
}
