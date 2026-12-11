# moodle-notifications

Microserviço de notificações do Moodle (Aula 13). Recebe eventos do Moodle (matrícula,
nota publicada, prazo de atividade) e registra a notificação que seria enviada ao aluno.
É um serviço **independente**: tem seu próprio código, imagem, pipeline
(`.github/workflows/notifications-ci.yml`) e repositório no ECR, e é atualizado sem
redeploy do Moodle.

```
navegador ──► proxy nginx :8080 ──┬── /                   ──► moodle-blue | moodle-green
                                  └── /api/notifications/ ──► notifications :3001
```

## Contrato

| Método | Rota (direta / via proxy) | Descrição |
|---|---|---|
| POST | `/notifications/send` · `/api/notifications/send` | registra a notificação (201) |
| GET | `/notifications[?type=]` · `/api/notifications` | lista |
| GET | `/notifications/course/:id` · `/api/notifications/course/:id` | notificações de um curso |
| GET | `/health` · `/api/notifications/health` | health check |

```json
{ "courseId": 42, "userEmail": "aluna@unifaat.edu.br",
  "type": "grade_released", "message": "Sua nota da P2 foi publicada" }
```
`type`: `enrolment` · `grade_released` · `assignment_due` · `course_updated`.
Validação: 400 com a lista de erros, 413 acima de 16 KB, e-mail mascarado no log.

## Rodar

```bash
npm test                                   # 11 testes (node:test, sem dependências)
docker build -t moodle-notifications:local .
# junto do Moodle (proxy em :8080)
docker compose -f ../../deploy/blue-green/docker-compose.yml up -d notifications
./e2e.sh http://localhost:8080             # teste ponta a ponta pelo proxy
```

## Decisões
- **Sem dependências npm:** `node:http` resolve, a superfície de ataque é mínima e não há `npm ci` no build.
- **Imagem:** `node:22-alpine` + `apk upgrade`, usuário `node`, `HEALTHCHECK`, container `read_only`
  e `no-new-privileges` no compose. Scan do ECR: **0 findings** na 1.0.0.
- **Pipeline com `paths`:** só roda quando o serviço muda; o deploy recria apenas o container
  `notifications` (`--no-deps`), sem tocar nas cores do Moodle.
- **Armazenamento em memória** (como pede a aula). Próximo passo: tabela no PostgreSQL do Moodle ou DynamoDB.
