# =============================================================================
# Main Configuration — Root Module
# =============================================================================
# TODO: Review module configurations before running terraform apply

# -----------------------------------------------------------------------------
# Networking Module
# -----------------------------------------------------------------------------
module "networking" {
  source = "./modules/networking"

  project_name          = var.project_name
  vpc_cidr              = var.vpc_cidr
  public_subnet_cidr    = var.public_subnet_cidr
  public_subnet_b_cidr  = var.public_subnet_b_cidr
  private_subnet_a_cidr = var.private_subnet_a_cidr
  private_subnet_b_cidr = var.private_subnet_b_cidr
  ssh_allowed_cidr      = var.ssh_allowed_cidr
}

# -----------------------------------------------------------------------------
# Compute Module
# -----------------------------------------------------------------------------
module "compute" {
  source = "./modules/compute"

  project_name      = var.project_name
  instance_type     = var.ec2_instance_type
  ssh_key_name      = var.ssh_key_name
  public_subnet_id  = module.networking.public_subnet_id
  security_group_id = module.networking.ec2_security_group_id
  db_host           = module.database.db_address
  db_name           = var.db_name
  db_username       = var.db_username
  db_password       = var.db_password
  app_repo_url      = var.app_repo_url
  app_repo_branch   = var.app_repo_branch
}

# -----------------------------------------------------------------------------
# Database Module
# -----------------------------------------------------------------------------
module "database" {
  source = "./modules/database"

  project_name          = var.project_name
  db_name               = var.db_name
  db_username           = var.db_username
  db_password           = var.db_password
  db_instance_class     = var.db_instance_class
  db_allocated_storage  = var.db_allocated_storage
  private_subnet_a_id   = module.networking.private_subnet_a_id
  private_subnet_b_id   = module.networking.private_subnet_b_id
  rds_security_group_id = module.networking.rds_security_group_id
}
