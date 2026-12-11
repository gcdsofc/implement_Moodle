# =============================================================================
# Variables — Root Module
# =============================================================================
# TODO: Review and customize default values before running terraform apply

variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name used for resource naming"
  type        = string
  default     = "moodle-challenge"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for public subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_a_cidr" {
  description = "CIDR block for private subnet in AZ A"
  type        = string
  default     = "10.0.2.0/24"
}

variable "private_subnet_b_cidr" {
  description = "CIDR block for private subnet in AZ B"
  type        = string
  default     = "10.0.3.0/24"
}

variable "ec2_instance_type" {
  description = "EC2 instance type for Moodle"
  type        = string
  default     = "t3.micro"
}

variable "ssh_allowed_cidr" {
  description = "CIDR block allowed to SSH into EC2 (restrict to your IP)"
  type        = string
  sensitive   = true # o IP do administrador não deve aparecer no plan nem no comentário da PR
  # TODO: Replace with your public IP (e.g., "203.0.113.5/32")
  # Find your IP at: https://whatismyipaddress.com/
}

variable "ssh_key_name" {
  description = "Name of the SSH key pair for EC2 access"
  type        = string
}

variable "db_name" {
  description = "Database name for Moodle"
  type        = string
  default     = "moodle"
}

variable "db_username" {
  description = "Master username for RDS database"
  type        = string
  default     = "moodle"
  sensitive   = true
}

variable "db_password" {
  description = "Master password for RDS database"
  type        = string
  sensitive   = true
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t3.micro"
}

variable "db_allocated_storage" {
  description = "Allocated storage for RDS in GB"
  type        = number
  default     = 20
}

variable "public_subnet_b_cidr" {
  description = "CIDR block for the second public subnet (AZ B)"
  type        = string
  default     = "10.0.4.0/24"
}

variable "app_repo_url" {
  description = "Git repository cloned by the EC2 (contains docker/Dockerfile)"
  type        = string
  default     = "https://github.com/gcdsofc/implement_Moodle.git"
}

variable "app_repo_branch" {
  description = "Branch cloned by the EC2"
  type        = string
  default     = "main"
}
