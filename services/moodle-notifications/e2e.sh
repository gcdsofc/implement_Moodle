#!/usr/bin/env bash
# Teste E2E: Moodle (proxy) -> moodle-notifications, passando pelo mesmo nginx
# que atende o Moodle (rota /api/notifications/). Uso: ./e2e.sh [url-base]
set -euo pipefail
BASE="${1:-http://localhost:8080}"
ok() { echo "  OK  $*"; }
falha() { echo "  FALHA  $*"; exit 1; }

echo "E2E em $BASE"
code=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/")
[[ "$code" =~ ^(200|30[0-9])$ ]] && ok "Moodle responde pelo proxy (HTTP $code)" || falha "Moodle HTTP $code"

h=$(curl -sf "$BASE/api/notifications/health") && ok "health do serviço: $h" || falha "health"

curso=$((RANDOM % 9000 + 1000))
resp=$(curl -sf -X POST "$BASE/api/notifications/send" -H 'Content-Type: application/json' \
  -d "{\"courseId\":$curso,\"userEmail\":\"aluno.e2e@unifaat.edu.br\",\"type\":\"enrolment\",\"message\":\"Você foi matriculado no curso $curso\"}")
id=$(echo "$resp" | sed -n 's/.*"id":"\([^"]*\)".*/\1/p')
[ -n "$id" ] && ok "POST /send criou a notificação $id" || falha "POST /send: $resp"

lista=$(curl -sf "$BASE/api/notifications/course/$curso")
echo "$lista" | grep -q "$id" && ok "GET /notifications/course/$curso retorna a notificação" || falha "consulta: $lista"

code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/api/notifications/send" -H 'Content-Type: application/json' -d '{"courseId":"x"}')
[ "$code" = 400 ] && ok "payload inválido rejeitado (400)" || falha "esperava 400, veio $code"
echo "E2E concluído com sucesso"
