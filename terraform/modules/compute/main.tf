# =============================================================================
# Compute Module — EC2 Instance with Docker
# =============================================================================
# TODO: Review instance type, AMI selection, and user_data script before deployment

# -----------------------------------------------------------------------------
# Data Source: Latest Amazon Linux 2023 AMI
# -----------------------------------------------------------------------------
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# -----------------------------------------------------------------------------
# Data Source: IAM Instance Profile (LabRole)
# -----------------------------------------------------------------------------
data "aws_iam_instance_profile" "lab_role" {
  name = "LabInstanceProfile"
}

# -----------------------------------------------------------------------------
# AWS Key Pair
# TODO: Generate SSH key pair before running terraform apply
# -----------------------------------------------------------------------------
resource "aws_key_pair" "moodle" {
  key_name   = var.ssh_key_name
  public_key = file("${path.module}/${var.ssh_key_name}.pub")

  tags = {
    Name = "${var.project_name}-key"
  }
}

# -----------------------------------------------------------------------------
# EC2 Instance — Moodle
# -----------------------------------------------------------------------------
resource "aws_instance" "moodle" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [var.security_group_id]
  key_name               = aws_key_pair.moodle.key_name
  iam_instance_profile   = data.aws_iam_instance_profile.lab_role.name

  user_data = templatefile("${path.module}/user_data.sh", {
    db_host         = var.db_host
    db_name         = var.db_name
    db_username     = var.db_username
    db_password     = var.db_password
    app_repo_url    = var.app_repo_url
    app_repo_branch = var.app_repo_branch
  })

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    delete_on_termination = true
  }

  tags = {
    Name = "${var.project_name}-ec2"
  }
}
