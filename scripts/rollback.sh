#!/usr/bin/env bash
# =============================================================================
# rollback.sh — Rollback instantâneo do Blue/Green (Aula 11)
#
# Uso: scripts/rollback.sh
#   Volta 100% do tráfego para a cor que NÃO está ativa (a versão anterior,
#   que o blue-green-deploy.sh mantém rodando). Também cancela um canary em curso.
#   Não há build, pull nem restart: é só um reload do proxy (segundos).
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib-bluegreen.sh"

ATIVA="$(estado_get ativa)"
CANARY="$(estado_get canary)"

if [ -n "$CANARY" ]; then
  log "canary em andamento ($CANARY) — cancelando: 100% para '$ATIVA'"
  escrever_upstream "$ATIVA"
  recarregar_proxy
  estado_set "$ATIVA"
  amostrar_trafego 20
  exit 0
fi

ANTERIOR="$(outra_cor "$ATIVA")"
log "rollback: $ATIVA -> $ANTERIOR"
health_cor "$ANTERIOR" 5 || { log "ATENÇÃO: '$ANTERIOR' não respondeu; rollback abortado"; exit 1; }
escrever_upstream "$ANTERIOR"
recarregar_proxy
estado_set "$ANTERIOR"
amostrar_trafego 20
log "rollback concluído: tráfego em '$ANTERIOR'"
