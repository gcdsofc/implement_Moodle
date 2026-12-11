#!/usr/bin/env bash
# =============================================================================
# canary.sh — Liberação gradual (Canary) do Moodle (Aula 11)
#
# Uso:
#   scripts/canary.sh <cor-canary> <percentual>
#     ex.: scripts/canary.sh green 10    # 10% do tráfego para green
#          scripts/canary.sh green 50
#          scripts/canary.sh green 100   # promove: green vira a cor ativa
#          scripts/canary.sh green 0     # aborta o canary: 100% volta para a ativa
#
# A cor canary precisa estar no ar (scripts/blue-green-deploy.sh já sobe as duas).
# Usuários logados ficam presos à mesma cor (cookie MoodleSession) para não
# alternar de versão no meio da navegação.
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib-bluegreen.sh"

CANARY="${1:?informe a cor canary: blue ou green}"
PCT="${2:?informe o percentual (0-100)}"
validar_cor "$CANARY"
[[ "$PCT" =~ ^[0-9]+$ ]] && [ "$PCT" -le 100 ] || { echo "percentual inválido: $PCT" >&2; exit 2; }

ATIVA="$(estado_get ativa)"
[ "$CANARY" != "$ATIVA" ] || { echo "'$CANARY' já é a cor ativa; escolha a outra cor como canary" >&2; exit 2; }

log "health check de moodle-$CANARY antes de liberar tráfego"
health_cor "$CANARY" 10 || { log "ABORTADO: moodle-$CANARY não está saudável"; exit 1; }

if [ "$PCT" -ge 100 ]; then
  log "promovendo '$CANARY' a 100% (vira a cor ativa)"
  escrever_upstream "$CANARY"
  recarregar_proxy
  estado_set "$CANARY"
elif [ "$PCT" -eq 0 ]; then
  log "abortando canary: 100% de volta para '$ATIVA'"
  escrever_upstream "$ATIVA"
  recarregar_proxy
  estado_set "$ATIVA"
else
  log "canary: ${PCT}% -> $CANARY | $((100 - PCT))% -> $ATIVA"
  escrever_upstream "$ATIVA" "$CANARY" "$PCT"
  recarregar_proxy
  estado_set "$ATIVA" "$CANARY:$PCT"
fi

amostrar_trafego "${AMOSTRA:-100}"
