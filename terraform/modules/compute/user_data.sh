#!/bin/bash
# =============================================================================
# User Data Script — EC2 Bootstrap for Moodle
# =============================================================================
# Roda UMA vez, no primeiro boot da EC2 (cloud-init).
# É um template do Terraform (templatefile): os marcadores cifrão+chaves com
# db_host, db_name etc. são trocados pelos valores reais ANTES de o script
# chegar na EC2. Variáveis do próprio bash usam cifrão DUPLO no template para
# o Terraform não tentar substituí-las (na EC2 elas chegam com um cifrão só).
#
# Fluxo: swap → Docker + Git → Compose v2 → clona o repositório → .env com o
#        RDS → docker compose up -d (build do MESMO Dockerfile do ambiente local)
#
# TODO: (melhoria futura) publicar a imagem no ECR e só fazer pull aqui.
# =============================================================================

set -euo pipefail

# Log de tudo em /var/log/user-data.log (veja com: sudo cat /var/log/user-data.log)
exec > >(tee /var/log/user-data.log) 2>&1

echo "=========================================="
echo "Starting EC2 User Data Script"
echo "=========================================="
date

APP_DIR=/home/ec2-user/moodle

# -----------------------------------------------------------------------------
# 1. Swap de 2 GB — a t3.micro tem só 1 GB de RAM e o build do PHP precisa de mais
# -----------------------------------------------------------------------------
echo "[1/6] Creating 2 GB swap..."
if [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=1M count=2048
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# -----------------------------------------------------------------------------
# 2. Docker Engine + Git (repositório oficial do Amazon Linux 2023)
# -----------------------------------------------------------------------------
echo "[2/6] Installing Docker and Git..."
dnf install -y docker git
systemctl enable --now docker
usermod -aG docker ec2-user
docker --version

# -----------------------------------------------------------------------------
# 3. Docker Compose v2 e Buildx como PLUGINS do Docker (comando "docker compose")
#    O Buildx é necessário para o Compose fazer o build da imagem.
# -----------------------------------------------------------------------------
echo "[3/6] Installing Docker Compose v2 and Buildx plugins..."
PLUGINS_DIR=/usr/local/lib/docker/cli-plugins
mkdir -p "$${PLUGINS_DIR}"
curl -fsSL "https://github.com/docker/compose/releases/download/v2.29.7/docker-compose-linux-x86_64" \
  -o "$${PLUGINS_DIR}/docker-compose"
curl -fsSL "https://github.com/docker/buildx/releases/download/v0.17.1/buildx-v0.17.1.linux-amd64" \
  -o "$${PLUGINS_DIR}/docker-buildx"
chmod +x "$${PLUGINS_DIR}/docker-compose" "$${PLUGINS_DIR}/docker-buildx"
docker compose version

# -----------------------------------------------------------------------------
# 4. Código da aplicação: clona o repositório para usar o docker/Dockerfile
#    (o mesmo testado localmente — imagens Bitnami gratuitas não existem mais)
# -----------------------------------------------------------------------------
echo "[4/6] Cloning application repository..."
mkdir -p "$${APP_DIR}"
rm -rf "$${APP_DIR}/src"
git clone --depth 1 --branch "${app_repo_branch}" "${app_repo_url}" "$${APP_DIR}/src"

# -----------------------------------------------------------------------------
# 5. .env com as credenciais do RDS e docker-compose.yml da nuvem
#    <<'EOF' (com aspas) = o bash NÃO interpreta cifrão dentro do bloco
# -----------------------------------------------------------------------------
echo "[5/6] Writing .env and docker-compose.yml..."
cat > "$${APP_DIR}/.env" <<'EOF'
MOODLE_DATABASE_HOST=${db_host}
MOODLE_DATABASE_PORT_NUMBER=5432
MOODLE_DATABASE_NAME=${db_name}
MOODLE_DATABASE_USER=${db_username}
MOODLE_DATABASE_PASSWORD=${db_password}
EOF
chmod 600 "$${APP_DIR}/.env"

# Na nuvem só existe o serviço moodle: o banco é o RDS, não um contêiner.
cat > "$${APP_DIR}/docker-compose.yml" <<'EOF'
services:
  moodle:
    build:
      context: ./src/docker
      dockerfile: Dockerfile
    image: moodle-challenge:latest
    restart: unless-stopped
    ports:
      - "80:80"
    env_file:
      - .env
    volumes:
      - moodledata:/var/moodledata

volumes:
  moodledata:
EOF

chown -R ec2-user:ec2-user "$${APP_DIR}"

# -----------------------------------------------------------------------------
# 6. Sobe o Moodle (restart: unless-stopped faz ele voltar após reboot)
# -----------------------------------------------------------------------------
echo "[6/6] Starting Moodle with Docker Compose..."
cd "$${APP_DIR}"
docker compose up -d --build
docker compose ps

echo "=========================================="
echo "EC2 User Data Script Completed!"
echo "Moodle should be accessible on port 80"
echo "=========================================="
date
