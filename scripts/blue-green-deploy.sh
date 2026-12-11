#!/usr/bin/env bash
# =============================================================================
# blue-green-deploy.sh — Deploy Blue/Green do Moodle (Aula 11)
#
# Uso:
#   scripts/blue-green-deploy.sh <cor-destino> [imagem]
#     ex.: scripts/blue-green-deploy.sh green docker-moodle:4.1.2
#
# Fluxo (zero downtime):
#   1. sobe/atualiza SÓ a cor ociosa com a imagem nova (a ativa continua atendendo)
#   2. health check da cor nova por dentro da rede, sem tráfego de usuário
#   3. troca o proxy para a cor nova (nginx reload: conexões em andamento terminam)
#   4. confere pelo proxy que a cor nova está respondendo
#   5. mantém a cor antiga rodando -> rollback instantâneo (scripts/rollback.sh)
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib-bluegreen.sh"

DESTINO="${1:?informe a cor destino: blue ou green}"
IMAGEM="${2:-}"
validar_cor "$DESTINO"
ATIVA="$(estado_get ativa)"

log "cor ativa: $ATIVA | destino: $DESTINO | imagem: ${IMAGEM:-(mantém a atual)}"

# Primeira execução: cria o upstream apontando para a cor ativa e sobe tudo
if [ ! -f "$UPSTREAM_FILE" ]; then
  log "primeira execução: inicializando roteamento em '$ATIVA'"
  escrever_upstream "$ATIVA"
  estado_set "$ATIVA"
fi

# Registra a imagem da cor destino (images.env é lido pelo compose)
if [ -n "$IMAGEM" ]; then
  VAR="MOODLE_IMAGE_$(echo "$DESTINO" | tr '[:lower:]' '[:upper:]')"
  touch "$IMAGES_FILE"
  grep -v "^$VAR=" "$IMAGES_FILE" > "$IMAGES_FILE.tmp" || true
  echo "$VAR=$IMAGEM" >> "$IMAGES_FILE.tmp"
  mv "$IMAGES_FILE.tmp" "$IMAGES_FILE"
fi

log "[1/5] subindo db, proxy e moodle-$(outra_cor "$DESTINO") (sem recriar)"
compose up -d --no-recreate db proxy "moodle-$(outra_cor "$DESTINO")"

log "[1/5] (re)criando moodle-$DESTINO com a imagem nova"
compose up -d --force-recreate --no-deps "moodle-$DESTINO"

log "[2/5] health check de moodle-$DESTINO (antes de receber tráfego)"
if ! health_cor "$DESTINO"; then
  log "ABORTADO: moodle-$DESTINO não ficou saudável. Tráfego continua em '$ATIVA'."
  exit 1
fi

log "[3/5] trocando o tráfego: $ATIVA -> $DESTINO"
escrever_upstream "$DESTINO"
recarregar_proxy
estado_set "$DESTINO"

log "[4/5] validando pelo proxy ($PROXY_URL)"
amostrar_trafego 20

log "[5/5] concluído. '$(outra_cor "$DESTINO")' segue rodando para rollback instantâneo:"
log "      scripts/rollback.sh   (volta o tráfego para '$(outra_cor "$DESTINO")')"
