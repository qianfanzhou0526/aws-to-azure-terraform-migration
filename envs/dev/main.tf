locals {
  name_prefix = "${var.project}-${var.env}"
  tags = {
    Project = var.project
    Env     = var.env
  }
}

module "network" {
  source = "../../modules/network"

  name_prefix         = local.name_prefix
  location            = var.location
  tags                = local.tags
  vnet_cidr           = var.vnet_cidr
  appgw_subnet_cidr   = var.appgw_subnet_cidr
  backend_subnet_cidr = var.backend_subnet_cidr
}

module "security" {
  source = "../../modules/security"

  name_prefix         = local.name_prefix
  location            = var.location
  resource_group_name = module.network.resource_group_name
  tags                = local.tags
  appgw_subnet_id     = module.network.appgw_subnet_id
  backend_subnet_id   = module.network.backend_subnet_id
  appgw_subnet_cidr   = var.appgw_subnet_cidr
  backend_subnet_cidr = var.backend_subnet_cidr
}

module "compute" {
  source = "../../modules/compute"

  name_prefix          = local.name_prefix
  location             = var.location
  resource_group_name  = module.network.resource_group_name
  tags                 = local.tags
  subnet_id            = module.security.backend_subnet_id
  vm_count             = var.vm_count
  vm_size              = var.vm_size
  zones                = var.vm_zones
  image                = var.vm_image
  admin_username       = var.admin_username
  admin_ssh_public_key = var.admin_ssh_public_key
}

module "application_gateway" {
  source = "../../modules/application_gateway"

  name_prefix         = local.name_prefix
  location            = var.location
  resource_group_name = module.network.resource_group_name
  tags                = local.tags
  # AppGW Subnet NSG（Azure 必須ルールを含む）関連付け後の Subnet ID を参照して作成する
  subnet_id    = module.security.appgw_subnet_id
  capacity     = var.appgw_capacity
  zones        = var.appgw_zones
  backend_nics = module.compute.nics
}

module "monitoring" {
  source = "../../modules/monitoring"

  name_prefix                    = local.name_prefix
  location                       = var.location
  resource_group_name            = module.network.resource_group_name
  tags                           = local.tags
  vm_ids                         = module.compute.vm_ids
  appgw_id                       = module.application_gateway.id
  alert_emails                   = var.alert_emails
  log_retention_days             = var.log_retention_days
  error_patterns                 = var.error_patterns
  cpu_threshold                  = var.cpu_threshold
  appgw_response_5xx_threshold   = var.appgw_response_5xx_threshold
  backend_response_5xx_threshold = var.backend_response_5xx_threshold
  unhealthy_host_threshold       = var.unhealthy_host_threshold
}
