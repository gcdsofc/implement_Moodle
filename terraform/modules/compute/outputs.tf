# =============================================================================
# Outputs — Compute Module
# =============================================================================
# TODO: Add additional instance metadata outputs if needed for monitoring

output "instance_id" {
  description = "ID of the EC2 instance"
  value       = aws_instance.moodle.id
}

output "public_ip" {
  description = "Public IP address of the EC2 instance"
  value       = aws_instance.moodle.public_ip
}

output "public_dns" {
  description = "Public DNS name of the EC2 instance"
  value       = aws_instance.moodle.public_dns
}
