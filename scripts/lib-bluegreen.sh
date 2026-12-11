#!/usr/bin/env bash
# Funções compartilhadas pelos scripts de Blue/Green, Canary e Rollback (Aulas 11 e 12).
# Uso: source "$(dirname "$0")/lib-bluegreen.sh"

BG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../deploy/blue-green" && pwd)"
RUNTIME_DIR="$BG_DIR/nginx/runtime"
UPSTREAM_FILE="$RUNTIME_DIR/upstream.conf"
STATE_FILE="$RUNTIME_DIR/state"          # cor ativa e % do canary
IMAGES_FILE="$BG_DIR/images.env"         # imagem de cada cor
HISTORY_FILE="$RUNTIME_DIR/history.log"  # histórico de trocas (para rollback/auditoria)
PROXY_URL="${PROXY_URL:-http://localhost:${PROXY_PORT:-8080}}"

compose() {
  local args=(-f "$BG_DIR/docker-compose.yml" --project-directory "$BG_DIR")
  [ -f "$BG_DIR/.env" ] && args+=(--env-file "$BG_DIR/.env")
  [ -f "$IMAGES_FILE" ] && args+=(--env-file "$IMAGES_FILE")
  docker compose "${args[@]}" "$@"
}

log() { echo "[$(date '+%H:%M:%S')] $*"; }

outra_cor() { [ "$1" = "blue" ] && echo green || echo blue; }

validar_cor() {
  case "$1" in blue|green) ;; *) echo "cor inválida: '$1' (use blue ou green)" >&2; exit 2 ;; esac
}

# Lê "ativa=<cor> canary=<cor>:<pct>" do arquivo de estado
estado_get() {
  local chave="$1"
  [ -f "$STATE_FILE" ] || { [ "$chave" = ativa ] && echo blue; return; }
  sed -n "s/^$chave=//p" "$STATE_FILE"
}

estado_set() {
  local ativa="$1" canary="${2:-}"
  mkdir -p "$RUNTIME_DIR"
  printf 'ativa=%s\ncanary=%s\n' "$ativa" "$canary" > "$STATE_FILE"
  printf '%s ativa=%s canary=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "$ativa" "${canary:-none}" >> "$HISTORY_FILE"
}

# Gera o upstream.conf.
#   escrever_upstream <cor-base>                 -> 100% na cor-base
#   escrever_upstream <cor-base> <cor-canary> <pct> -> pct% na cor-canary, resto na base
# Usuários logados (cookie MoodleSession) ficam "grudados" na mesma cor; anônimos
# são sorteados por requisição.
escrever_upstream() {
  local base="$1" canary="${2:-}" pct="${3:-0}"
  mkdir -p "$RUNTIME_DIR"
  local regras="    *   $base;"
  if [ -n "$canary" ] && [ "$pct" -gt 0 ]; then
    if [ "$pct" -ge 100 ]; then
      regras="    *   $canary;"
    else
      regras="    ${pct}%   $canary;
    *   $base;"
    fi
  fi
  # ">" reescreve o mesmo arquivo (o diretório é montado no container do proxy)
  cat > "$UPSTREAM_FILE" <<EOF
# GERADO por scripts/ em $(date '+%Y-%m-%d %H:%M:%S') — não editar à mão
# Sem bloco "upstream" estático: o nome do container é resolvido na hora da
# requisição (resolver do Docker em default.conf). Assim o "nginx -t" do reload
# não falha quando uma cor está parada — exatamente o momento do rollback.
map \$deploy_color \$bg_backend {
    blue   moodle-blue;
    green  moodle-green;
}

map \$cookie_MoodleSession \$bg_chave {
    ""      \$request_id;
    default \$cookie_MoodleSession;
}

split_clients "\$bg_chave" \$deploy_color {
$regras
}
EOF
}

recarregar_proxy() {
  compose exec -T proxy nginx -t -q
  compose exec -T proxy nginx -s reload
  sleep 1
}

# Health check de uma cor, de dentro da rede do compose (antes de receber tráfego).
# Moodle sem instalação concluída responde 303 para /install.php: também conta como "no ar".
health_cor() {
  local cor="$1" tentativas="${2:-30}" codigo
  for i in $(seq 1 "$tentativas"); do
    # curl existe na imagem do Moodle (docker/Dockerfile); testa o Apache do próprio container
    codigo=$(compose exec -T "moodle-$cor" curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://localhost/ 2>/dev/null || true)
    if [[ "$codigo" =~ ^(200|301|302|303)$ ]]; then
      log "health check moodle-$cor OK (HTTP $codigo) na tentativa $i"
      return 0
    fi
    sleep 2
  done
  log "health check moodle-$cor FALHOU (último HTTP: ${codigo:-sem resposta})"
  return 1
}

# Conta qual cor respondeu em N requisições pelo proxy (header X-Deploy-Color)
amostrar_trafego() {
  local n="${1:-100}" blue=0 green=0 erro=0 cor
  for _ in $(seq 1 "$n"); do
    cor=$(curl -s -o /dev/null -D - --max-time 5 "$PROXY_URL/" | tr -d '\r' | awk -F': ' 'tolower($1)=="x-deploy-color"{print $2}')
    case "$cor" in blue) blue=$((blue+1));; green) green=$((green+1));; *) erro=$((erro+1));; esac
  done
  echo "amostra de $n requisições -> blue=$blue green=$green sem_resposta=$erro"
}
