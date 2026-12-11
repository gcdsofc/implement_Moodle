#!/usr/bin/env bash
# =============================================================================
# chaos.sh — Experimentos de Chaos Engineering no Moodle (Aula 14)
#
# Cada experimento segue o método: estado estável -> hipótese -> injeção da falha
# -> observação (tempo até recuperar = RTO medido) -> conclusão.
# O blast radius é o ambiente local do deploy/blue-green (nunca produção).
#
# Uso:
#   scripts/chaos/chaos.sh crash-moodle      # processo do Moodle ativo morre
#   scripts/chaos/chaos.sh crash-notifications
#   scripts/chaos/chaos.sh db-down [segundos] # PostgreSQL fora do ar (padrão 30 s)
#   scripts/chaos/chaos.sh all
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/../lib-bluegreen.sh"

RTO_ALVO="${RTO_ALVO:-60}"   # segundos aceitáveis para recuperar
TIMEOUT="${TIMEOUT:-180}"

http_code() { curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$1" || true; }
moodle_ok() { [[ "$(http_code "$PROXY_URL/")" =~ ^(200|30[0-9])$ ]]; }
notif_ok()  { [ "$(http_code "$PROXY_URL/api/notifications/health")" = 200 ]; }
# health check PROFUNDO: o container do Moodle consegue abrir conexão com o PostgreSQL?
# (o raso acima só vê o Apache; achado do experimento 3 — ver docs/chaos-engineering.md)
deep_ok() {
  compose exec -T "moodle-$(estado_get ativa)" php -r \
    '$c=@fsockopen(getenv("MOODLE_DATABASE_HOST") ?: "db", 5432, $e, $s, 2); exit($c ? 0 : 1);' >/dev/null 2>&1
}

estado_estavel() {
  local falhas=0
  for _ in 1 2 3 4 5; do moodle_ok || falhas=$((falhas+1)); notif_ok || falhas=$((falhas+1)); done
  [ "$falhas" -eq 0 ] && log "estado estável: Moodle e notifications respondendo (10/10)" \
    || { log "ABORTADO: sistema já não está estável ($falhas falhas). Não se injeta caos em sistema doente."; exit 1; }
}

# aguarda até a checagem passar; imprime os segundos de indisponibilidade observada
medir_recuperacao() {
  local checagem="$1" t0 caiu=0 primeira_falha=""
  t0=$(date +%s)
  while :; do
    agora=$(date +%s)
    if $checagem; then
      if [ "$caiu" -eq 1 ]; then echo $((agora - primeira_falha)); return 0; fi
      # ainda não detectou a queda; após 15 s sem queda, considera indisponibilidade 0
      if [ $((agora - t0)) -ge 15 ]; then echo 0; return 0; fi
    else
      [ "$caiu" -eq 0 ] && { caiu=1; primeira_falha=$agora; }
    fi
    [ $((agora - t0)) -ge "$TIMEOUT" ] && { echo "TIMEOUT"; return 1; }
    sleep 1
  done
}

concluir() {
  local nome="$1" rto="$2"
  if [ "$rto" = "TIMEOUT" ]; then
    log "RESULTADO [$nome]: NÃO RECUPEROU em ${TIMEOUT}s -> hipótese REFUTADA"
  elif [ "$rto" -le "$RTO_ALVO" ]; then
    log "RESULTADO [$nome]: indisponível por ${rto}s (alvo ${RTO_ALVO}s) -> hipótese CONFIRMADA"
  else
    log "RESULTADO [$nome]: indisponível por ${rto}s (> alvo ${RTO_ALVO}s) -> hipótese REFUTADA"
  fi
}

exp_crash_moodle() {
  local cor; cor="$(estado_get ativa)"
  echo; log "=== EXPERIMENTO 1: crash do processo do Moodle ativo (moodle-$cor) ==="
  log "hipótese: a restart policy (unless-stopped) reinicia o container e o Moodle volta em < ${RTO_ALVO}s"
  estado_estavel
  log "injetando: kill do PID 1 (apache) dentro de moodle-$cor"
  compose exec -T "moodle-$cor" sh -c 'kill -TERM 1' >/dev/null 2>&1
  rto=$(medir_recuperacao moodle_ok)
  log "reinícios do container: $(docker inspect -f '{{.RestartCount}}' "$(compose ps -q "moodle-$cor")")"
  concluir "crash-moodle" "$rto"
}

exp_crash_notifications() {
  echo; log "=== EXPERIMENTO 2: crash do microserviço notifications ==="
  log "hipótese: o Moodle continua respondendo (falha isolada) e o serviço volta sozinho em < ${RTO_ALVO}s"
  estado_estavel
  log "injetando: kill do processo node (PID 1) do container notifications"
  compose exec -T notifications sh -c 'kill -TERM 1' >/dev/null 2>&1
  sleep 1
  local m; m=$(http_code "$PROXY_URL/")
  log "Moodle durante a falha do notifications: HTTP $m (isolamento $([[ "$m" =~ ^(200|30[0-9])$ ]] && echo OK || echo FALHOU))"
  rto=$(medir_recuperacao notif_ok)
  concluir "crash-notifications" "$rto"
}

exp_db_down() {
  local dur="${1:-30}"
  echo; log "=== EXPERIMENTO 3: PostgreSQL indisponível por ${dur}s ==="
  log "hipótese: o monitoramento DETECTA a queda do banco, notifications não é afetado e o"
  log "          Moodle volta sozinho em < ${RTO_ALVO}s depois que o banco retorna"
  estado_estavel
  deep_ok && log "health profundo (Moodle -> PostgreSQL) antes: OK"
  log "injetando: docker compose stop db"
  compose stop db >/dev/null 2>&1
  local t_fim=$(( $(date +%s) + dur )) cods="" profundo=""
  while [ "$(date +%s)" -lt "$t_fim" ]; do
    cods="$cods $(http_code "$PROXY_URL/login/index.php")"
    deep_ok && profundo="$profundo OK" || profundo="$profundo FALHA"
    sleep 3
  done
  log "health RASO (HTTP do Moodle) com o banco fora: $(echo $cods | tr ' ' '\n' | sort | uniq -c | awk '{printf "%sx HTTP %s; ", $1, $2}')"
  log "health PROFUNDO com o banco fora:             $(echo $profundo | tr ' ' '\n' | sort | uniq -c | awk '{printf "%sx %s; ", $1, $2}')"
  log "notifications com o banco fora: HTTP $(http_code "$PROXY_URL/api/notifications/health") (não depende do banco)"
  if echo "$cods" | grep -qvE '^( (200|30[0-9]))+$'; then
    log "-> o health raso detectou a falha"
  else
    log "-> ACHADO: o health raso NÃO detectou a falha (falso saudável); só o profundo detectou"
  fi
  log "restaurando: docker compose start db"
  compose start db >/dev/null 2>&1
  local t0; t0=$(date +%s)
  until deep_ok; do
    [ $(( $(date +%s) - t0 )) -ge "$TIMEOUT" ] && { concluir "db-down" TIMEOUT; return; }
    sleep 1
  done
  concluir "db-down (recuperação medida pelo health profundo)" "$(( $(date +%s) - t0 ))"
}

case "${1:-}" in
  crash-moodle) exp_crash_moodle ;;
  crash-notifications) exp_crash_notifications ;;
  db-down) exp_db_down "${2:-30}" ;;
  all) exp_crash_moodle; exp_crash_notifications; exp_db_down "${2:-30}" ;;
  *) echo "uso: $0 {crash-moodle|crash-notifications|db-down [s]|all}"; exit 2 ;;
esac
