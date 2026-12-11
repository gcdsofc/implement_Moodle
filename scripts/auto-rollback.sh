#!/usr/bin/env bash
# =============================================================================
# auto-rollback.sh — Política de rollback automático do Moodle (Aula 12)
#
# Monitora o tráfego real pelo proxy em janelas de tempo e dispara
# scripts/rollback.sh quando a versão nova viola o SLO:
#   - taxa de erro 5xx da cor monitorada  > MAX_ERROR_PCT (padrão 5%)
#   - ou latência p95                     > MAX_P95_MS    (padrão 3000 ms)
# por CONSECUTIVE janelas seguidas (padrão 2), evitando rollback por um pico isolado.
#
# Uso:
#   scripts/auto-rollback.sh                    # monitora a cor canary (ou a ativa)
#   WINDOW=15 CHECKS=8 scripts/auto-rollback.sh
#
# Variáveis: WINDOW (s por janela, 20), CHECKS (nº máx. de janelas, 15),
#            REQS (requisições sintéticas por janela, 30), MAX_ERROR_PCT, MAX_P95_MS,
#            CONSECUTIVE, DRY_RUN=1 (só avisa, não executa o rollback)
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib-bluegreen.sh"

WINDOW="${WINDOW:-20}"
CHECKS="${CHECKS:-15}"
REQS="${REQS:-30}"
MAX_ERROR_PCT="${MAX_ERROR_PCT:-5}"
MAX_P95_MS="${MAX_P95_MS:-3000}"
CONSECUTIVE="${CONSECUTIVE:-2}"
PY="${PYTHON:-python}"

CANARY="$(estado_get canary)"
ALVO="${CANARY%%:*}"
[ -n "$ALVO" ] || ALVO="$(estado_get ativa)"
log "monitorando a cor '$ALVO' | SLO: erro<=${MAX_ERROR_PCT}% e p95<=${MAX_P95_MS}ms | ${CONSECUTIVE} janelas ruins => rollback"

ruins=0
for janela in $(seq 1 "$CHECKS"); do
  inicio="$(date -u '+%Y-%m-%dT%H:%M:%S')"
  # tráfego sintético (em produção seria o tráfego real dos usuários)
  for _ in $(seq 1 "$REQS"); do
    curl -s -o /dev/null --max-time 5 "$PROXY_URL/" || true
    sleep "$(awk "BEGIN{print $WINDOW/$REQS}")"
  done

  # métricas da janela a partir do log JSON do proxy
  metricas=$(compose logs --no-log-prefix --since "${inicio}Z" proxy 2>/dev/null \
    | "$PY" "$(dirname "$0")/aiops/log_metrics.py" --color "$ALVO")
  read -r total erros pct p95 <<<"$metricas"
  status="OK"
  if [ "$total" -gt 0 ] && { awk "BEGIN{exit !($pct > $MAX_ERROR_PCT)}" || [ "$p95" -gt "$MAX_P95_MS" ]; }; then
    ruins=$((ruins + 1)); status="VIOLOU SLO ($ruins/$CONSECUTIVE)"
  else
    ruins=0
  fi
  log "janela $janela: cor=$ALVO req=$total 5xx=$erros (${pct}%) p95=${p95}ms -> $status"

  if [ "$ruins" -ge "$CONSECUTIVE" ]; then
    log "ROLLBACK AUTOMÁTICO disparado (cor '$ALVO' fora do SLO por $CONSECUTIVE janelas)"
    if [ "${DRY_RUN:-0}" = "1" ]; then
      log "DRY_RUN=1: rollback não executado"
    else
      bash "$(dirname "$0")/rollback.sh"
    fi
    exit 3
  fi
done
log "monitoramento concluído: '$ALVO' dentro do SLO em todas as janelas"
