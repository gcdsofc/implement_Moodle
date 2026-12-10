# =============================================================================
# Variables — Database Module
# =============================================================================
# TODO: Ensure database credentials are stored securely and not hardcoded

variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "db_name" {
  description = "Database name"
  type        = string
}

variable "db_username" {
  description = "Master username for database"
  type        = string
  sensitive   = true
}

variable "db_password" {
  description = "Master password for database"
  type        = string
  sensitive   = true
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
}

variable "db_allocated_storage" {
  description = "Allocated storage in GB"
  type        = number
}

variable "private_subnet_a_id" {
  description = "ID of private subnet in AZ A"
  type        = string
}

variable "private_subnet_b_id" {
  description = "ID of private subnet in AZ B"
  type        = string
}

variable "rds_security_group_id" {
  description = "ID of the RDS security group"
  type        = string
}
