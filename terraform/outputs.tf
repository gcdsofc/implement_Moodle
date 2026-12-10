# =============================================================================
# Outputs — Root Module
# =============================================================================
# TODO: Add additional outputs as needed for your infrastructure monitoring

output "vpc_id" {
  description = "ID of the VPC"
  value       = module.networking.vpc_id
}

output "ec2_public_ip" {
  description = "Public IP address of the EC2 instance"
  value       = module.compute.public_ip
}

output "ec2_public_dns" {
  description = "Public DNS name of the EC2 instance"
  value       = module.compute.public_dns
}

output "moodle_url" {
  description = "URL to access Moodle"
  value       = "http://${module.compute.public_dns}"
}

output "rds_endpoint" {
  description = "RDS PostgreSQL endpoint"
  value       = module.database.db_endpoint
  sensitive   = true
}

output "ssh_command" {
  description = "SSH command to connect to EC2 instance"
  value       = "ssh -i ${var.ssh_key_name}.pem ec2-user@${module.compute.public_dns}"
}
