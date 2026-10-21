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

variable "appgw_subnet_id" {
  description = "Application Gateway subnet ID (NSG association target)"
  type        = string
}

variable "backend_subnet_id" {
  description = "Backend subnet ID (NSG association target)"
  type        = string
}

variable "appgw_subnet_cidr" {
  description = "Application Gateway subnet CIDR (allowed source for backend HTTP)"
  type        = string
}

variable "backend_subnet_cidr" {
  description = "Backend subnet CIDR (destination of backend rules)"
  type        = string
}

variable "http_port" {
  description = "HTTP port allowed from Internet to AppGW and from AppGW subnet to backend"
  type        = number
  default     = 80
}

variable "ssh_port" {
  description = "SSH port denied from Internet to backend"
  type        = number
  default     = 22
}
