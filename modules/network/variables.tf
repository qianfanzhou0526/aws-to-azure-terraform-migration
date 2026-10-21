variable "name_prefix" {
  description = "Resource name prefix (<project>-<env>)"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
}

variable "vnet_cidr" {
  description = "VNet address space"
  type        = string
}

variable "appgw_subnet_cidr" {
  description = "Application Gateway subnet CIDR"
  type        = string
}

variable "backend_subnet_cidr" {
  description = "Backend subnet CIDR"
  type        = string
}
