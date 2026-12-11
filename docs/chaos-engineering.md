# Chaos Engineering e Governança (Aula 14)

## 1. Experimentos de caos (`scripts/chaos/chaos.sh`)

Método aplicado em cada experimento: **estado estável → hipótese → injeção → observação → conclusão**.
Blast radius: somente o ambiente local `deploy/blue-green` (o script aborta se o sistema já estiver instável).
Saída completa: [`evidencias-aulas/aula14-chaos.txt`](../evidencias-aulas/aula14-chaos.txt).

| # | Falha injetada | Hipótese | Observado (11/12/2026) | Conclusão |
|---|---|---|---|---|
| 1 | `kill -TERM 1` no Apache do Moodle ativo | restart policy recupera em < 60 s | fora por **4 s**, `RestartCount=1` | ✅ confirmada |
| 2 | `kill -TERM 1` no `notifications` | Moodle não é afetado; serviço volta sozinho | Moodle HTTP 302 durante a falha; notifications fora por **3 s** | ✅ confirmada (falha isolada) |
| 3 | `docker compose stop db` por 30 s | o monitoramento **detecta** a queda do banco | health raso (HTTP) seguiu **200**; só o health **profundo** (Moodle→PostgreSQL) acusou falha; recuperação em **6 s** após o banco voltar | ⚠️ achado: **falso saudável** |

### Achado principal (exp. 3)
O health check usado até a aula 12 (HTTP 2xx/3xx do Moodle) **não detecta a perda do banco**: o
Apache continua respondendo. Na AWS, o target group do ALB manteria a instância como `healthy`
com o Moodle quebrado, e o `auto-rollback.sh` não dispararia. Ações:
- `deep_ok()` (abre conexão do container do Moodle até o PostgreSQL) foi criado no `chaos.sh`;
- débito **TD-01 (prioridade alta)** em [`tech-debt.md`](tech-debt.md): usar o health profundo no ALB e no monitor de rollback;
- trocar de cor **não resolve** falha de banco (as duas cores compartilham o banco): é o runbook R3 da aula 12.

Observação honesta: o Moodle de teste local não concluiu a instalação, então as páginas vêm do
instalador (que não consulta o banco). Num Moodle instalado, a página daria erro de conexão, mas
o health check que só olha "o Apache respondeu?" continuaria com o mesmo ponto cego para outras
dependências (moodledata, cron, cache).

### RTO medido x alvo
| Cenário | RTO alvo | RTO medido |
|---|---|---|
| Crash do Moodle | 60 s | 4 s |
| Crash do notifications | 60 s | 3 s |
| Banco fora (após o retorno) | 60 s | 6 s |
| Versão ruim em canary (aula 12) | 120 s | ~40 s detecção + 6 s rollback |

## 2. Governança de código

| Item | Arquivo | Efeito |
|---|---|---|
| CODEOWNERS | `.github/CODEOWNERS` | revisor automático por área (terraform, deploy, services...) |
| Template de PR | `.github/pull_request_template.md` | o que muda / por que / como testei / checklist / rollback |
| Conventional Commits | `CONTRIBUTING.md` + `pr-governance.yml` | título do PR validado por regex |
| Guia de contribuição | `CONTRIBUTING.md` | fluxo de branch, comandos de teste e regras de segurança |
| Débito técnico | `docs/tech-debt.md` | registro priorizado (impacto × probabilidade), alimentado pelos experimentos |
| Agente de governança | `.github/workflows/pr-governance.yml` | valida título, descrição, arquivos proibidos (`.env`, `.tfstate`, chaves), padrões de segredo, tamanho e alerta de Terraform; comenta no PR e **falha** se houver erro |

### Branch protection (aplicar no GitHub)
Configuração do repositório, feita pelo dono em *Settings → Branches* ou com:
```bash
gh api -X PUT repos/gcdsofc/implement_Moodle/branches/main/protection --input - <<'JSON'
{
  "required_status_checks": { "strict": true, "contexts": ["Governança do PR"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 0, "require_code_owner_reviews": false },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
JSON
```
(0 aprovações porque o projeto tem um único mantenedor e o GitHub não deixa o autor aprovar o
próprio PR; num time, `required_approving_review_count: 1` + `require_code_owner_reviews: true`.)

### Agente Bedrock
O desenho da aula usa um agente do Amazon Bedrock para revisar PRs. No Learner Lab, a role
`voclabs` recebe `AccessDeniedException` em `bedrock:InvokeModel` (testado na aula 12), então o
"agente" foi implementado como regras determinísticas no `pr-governance.yml`. A integração com o
Bedrock seria mais um step chamando `aws bedrock-runtime converse` com o diff e o template,
igual ao `--bedrock` do `anomaly_report.py`.
