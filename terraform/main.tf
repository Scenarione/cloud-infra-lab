locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

module "network" {
  source = "./modules/network"

  name_prefix      = local.name_prefix
  aws_region       = var.aws_region
  vpc_cidr         = var.vpc_cidr
  edge_subnet_cidr = var.edge_subnet_cidr
  data_subnet_cidr = var.data_subnet_cidr
}

module "security" {
  source = "./modules/security"

  name_prefix    = local.name_prefix
  vpc_id         = module.network.vpc_id
  admin_ssh_cidr = var.admin_ssh_cidr
}

module "compute" {
  source = "./modules/compute"

  name_prefix           = local.name_prefix
  edge_subnet_id        = module.network.edge_subnet_id
  edge_sg_id            = module.security.edge_sg_id
  instance_profile_name = module.security.instance_profile_name
  instance_type         = var.instance_type
  ssh_public_key        = trimspace(file(pathexpand(var.ssh_public_key_path)))
  admin_ssh_cidr        = var.admin_ssh_cidr
  cloud_init_template   = "${path.module}/cloud-init/edge-init.yaml.tftpl"
}

module "audit" {
  source = "./modules/audit"

  name_prefix        = local.name_prefix
  aws_region         = var.aws_region
  vpc_id             = module.network.vpc_id
  log_retention_days = var.log_retention_days
  enable_guardduty   = var.enable_guardduty
}

resource "aws_budgets_budget" "monthly_cap" {
  count        = var.enable_budget_alert && var.budget_alert_email != "" ? 1 : 0
  name         = "budget-${local.name_prefix}"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_alert_email]
  }
}
