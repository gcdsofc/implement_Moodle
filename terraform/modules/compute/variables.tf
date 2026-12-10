# =============================================================================
# Variables — Compute Module
# =============================================================================
# TODO: Validate instance configuration and database credentials before apply

variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
}

variable "ssh_key_name" {
  description = "Name of the SSH key pair"
  type        = string
}

variable "public_subnet_id" {
  description = "ID of the public subnet"
  type        = string
}

variable "security_group_id" {
  description = "ID of the EC2 security group"
  type        = string
}

variable "db_host" {
  description = "Database host endpoint"
  type        = string
}

variable "db_name" {
  description = "Database name"
  type        = string
}

variable "db_username" {
  description = "Database username"
  type        = string
  sensitive   = true
}

variable "db_password" {
  description = "Database password"
  type        = string
  sensitive   = true
}

variable "app_repo_url" {
  description = "Repositorio Git clonado pela EC2 (contem docker/Dockerfile)"
  type        = string
}

variable "app_repo_branch" {
  description = "Branch do repositorio clonada pela EC2"
  type        = string
}
