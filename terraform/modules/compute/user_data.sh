#!/bin/bash
# =============================================================================
# User Data Script — EC2 Bootstrap for Moodle
# =============================================================================
# This script runs on first boot of the EC2 instance.
# It installs Docker, Docker Compose, and starts the Moodle container.
# =============================================================================

set -e

# Log all output to /var/log/user-data.log
exec > >(tee /var/log/user-data.log)
exec 2>&1

echo "=========================================="
echo "Starting EC2 User Data Script"
echo "=========================================="
date

# -----------------------------------------------------------------------------
# 1. Update system packages
# -----------------------------------------------------------------------------
echo "[1/6] Updating system packages..."
dnf update -y

# -----------------------------------------------------------------------------
# 2. Install Docker
# -----------------------------------------------------------------------------
echo "[2/6] Installing Docker..."
dnf install -y docker

# Start and enable Docker service
systemctl start docker
systemctl enable docker

# Add ec2-user to docker group
usermod -aG docker ec2-user

# Verify Docker installation
docker --version

# -----------------------------------------------------------------------------
# 3. Install Docker Compose v2
# -----------------------------------------------------------------------------
echo "[3/6] Installing Docker Compose v2..."
DOCKER_COMPOSE_VERSION="v2.24.5"
curl -SL "https://github.com/docker/compose/releases/download/$${DOCKER_COMPOSE_VERSION}/docker-compose-linux-x86_64" \
  -o /usr/local/bin/docker-compose

chmod +x /usr/local/bin/docker-compose
ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose

# Verify Docker Compose installation
docker-compose --version

# -----------------------------------------------------------------------------
# 4. Create Moodle directory and configuration
# -----------------------------------------------------------------------------
echo "[4/6] Creating Moodle directory and configuration..."
mkdir -p /home/ec2-user/moodle
cd /home/ec2-user/moodle

# TODO: Download Dockerfile from repository or S3 bucket
# For now, create inline Dockerfile matching local development
cat > Dockerfile <<'DOCKERFILE'
FROM bitnami/moodle:4.5
USER root
RUN install_packages libpq-dev postgresql-client
RUN docker-php-ext-install pgsql
USER 1001
DOCKERFILE

# Create .env file with database credentials (using variables from templatefile)
cat > .env <<EOF
# Database configuration (PostgreSQL)
POSTGRES_DB=${db_name}
POSTGRES_USER=${db_username}
POSTGRES_PASSWORD=${db_password}

# Moodle database configuration
MOODLE_DATABASE_HOST=${db_host}
MOODLE_DATABASE_PORT_NUMBER=5432
MOODLE_DATABASE_NAME=${db_name}
MOODLE_DATABASE_USER=${db_username}
MOODLE_DATABASE_PASSWORD=${db_password}

# Moodle admin credentials (TODO: move to Secrets Manager)
MOODLE_USERNAME=admin
MOODLE_SITE_NAME=Moodle AWS Challenge
EOF

# Create docker-compose.yml
cat > docker-compose.yml <<'EOF'
version: '3.8'

services:
  moodle:
    build:
      context: .
      dockerfile: Dockerfile
    restart: unless-stopped
    ports:
      - "80:8080"
    environment:
      - MOODLE_DATABASE_TYPE=pgsql
      - MOODLE_DATABASE_HOST=$${MOODLE_DATABASE_HOST}
      - MOODLE_DATABASE_PORT_NUMBER=$${MOODLE_DATABASE_PORT_NUMBER}
      - MOODLE_DATABASE_NAME=$${MOODLE_DATABASE_NAME}
      - MOODLE_DATABASE_USER=$${MOODLE_DATABASE_USER}
      - MOODLE_DATABASE_PASSWORD=$${MOODLE_DATABASE_PASSWORD}
      - MOODLE_USERNAME=$${MOODLE_USERNAME}
      - MOODLE_SITE_NAME=$${MOODLE_SITE_NAME}
      - MOODLE_SKIP_BOOTSTRAP=no
    env_file:
      - .env
    volumes:
      - moodle_data:/bitnami/moodle
      - moodledata:/bitnami/moodledata

volumes:
  moodle_data:
  moodledata:
EOF

# Set proper ownership
chown -R ec2-user:ec2-user /home/ec2-user/moodle

# -----------------------------------------------------------------------------
# 5. Start Moodle with Docker Compose
# -----------------------------------------------------------------------------
echo "[5/6] Starting Moodle with Docker Compose..."
cd /home/ec2-user/moodle
docker-compose up -d

# -----------------------------------------------------------------------------
# 6. Wait for Moodle to be ready
# -----------------------------------------------------------------------------
echo "[6/6] Waiting for Moodle to be ready..."
sleep 30

# Check if Moodle is running
docker-compose ps

echo "=========================================="
echo "EC2 User Data Script Completed!"
echo "Moodle should be accessible on port 80"
echo "=========================================="
date
