# Runbook — Rollback e AIOps do Moodle (Aula 12)

## Metas
| Métrica | Meta | Medido no teste local (11/12/2026) |
|---|---|---|
| Detecção (MTTD) | < 1 min | ~40 s (2 janelas de 10–20 s após o crash) |
| Rollback (MTTR) | < 2 min | ~6 s entre o disparo e 100% em green |
| SLO de disponibilidade | erro 5xx ≤ 5% por janela | violado a partir de 16,7% → rollback |

## Rollback por estratégia
| Estratégia | Como voltar | Tempo | Script |
|---|---|---|---|
| Recreate (EC2 atual) | redeploy da tag anterior (`docker compose up -d` com a imagem antiga) | minutos, com downtime | — |
| Blue/Green | trocar o proxy de volta para a cor anterior (que continua rodando) | segundos | `scripts/rollback.sh` |
| Canary | peso 0 para a cor canary | segundos | `scripts/canary.sh <cor> 0` ou `rollback.sh` |
| Automático | monitor de SLO dispara o rollback | segundos após a detecção | `scripts/auto-rollback.sh` |

## Política de rollback automático (`scripts/auto-rollback.sh`)
1. Durante o canary/pós-deploy, o monitor mede **cada janela** pelo log JSON do proxy (`scripts/aiops/log_metrics.py`).
2. Uma janela é **ruim** se a cor monitorada tiver erro 5xx > `MAX_ERROR_PCT` (5%) **ou** p95 > `MAX_P95_MS` (3000 ms).
3. Com `CONSECUTIVE` (2) janelas ruins seguidas → `scripts/rollback.sh` (exit code 3).
   Duas janelas evitam rollback por um pico isolado; uma só deixaria o sistema "nervoso".
4. `DRY_RUN=1` só alerta (útil para calibrar limites antes de ligar a automação).

## Runbooks por sintoma (usados pelo diagnóstico do `anomaly_report.py`)

### R1 — Erros só na versão nova (uma cor)
**Sinais:** 5xx concentrado em uma cor; a outra limpa.
1. `scripts/rollback.sh` (ou deixar o `auto-rollback.sh` agir).
2. Confirmar: `curl -sI http://localhost:8080/ | grep X-Deploy-Color`.
3. Investigar a cor ruim **fora do tráfego**: `docker compose logs moodle-<cor>`.
4. Abrir issue com o relatório AIOps anexado; corrigir e refazer o deploy pela pipeline.

### R2 — Latência alta sem erros
**Sinais:** p95 acima da base, 5xx = 0.
1. `docker stats` (CPU/memória) e `df -h` no host.
2. `docker compose exec moodle-<cor> php admin/cli/purge_caches.php`.
3. Se o p95 continuar acima do SLO por 2 janelas: rollback (R1).

### R3 — Erros nas duas cores
**Sinais:** 5xx em blue **e** green. Trocar de cor não resolve (o problema é comum).
1. `docker compose exec db pg_isready` / RDS: status, conexões, armazenamento livre.
2. Espaço em disco do moodledata/EBS.
3. Corrupção de dados após upgrade de schema: restaurar o **snapshot do RDS** tirado antes do
   deploy (`aws rds restore-db-instance-to-point-in-time ...`) e voltar a imagem anterior.

## Banco de dados: o limite do rollback
Rollback de container não desfaz migração de banco. Para upgrades do Moodle:
- tirar **snapshot do RDS antes** do upgrade (`aws rds create-db-snapshot`);
- preferir migrações *expand → migrate → contract* (a versão antiga continua funcionando
  com o schema novo durante a janela de rollback);
- usar `maintenance mode` do Moodle (`php admin/cli/maintenance.php --enable`) nos upgrades com schema incompatível.

## AIOps (`scripts/aiops/anomaly_report.py`)
- Agrupa o log em janelas e compara cada uma com a **linha de base** das anteriores (z-score
  com piso de desvio, mesmo princípio das bandas do CloudWatch Anomaly Detection), além do SLO fixo de 5%.
- Correlaciona as anomalias com a cor e escolhe R1/R2/R3 automaticamente.
- `--bedrock` envia o resumo ao Amazon Bedrock (`bedrock-runtime converse`) para uma análise em
  linguagem natural. **No Learner Lab a chamada é negada** (`AccessDeniedException` em
  `bedrock:InvokeModel` para a role `voclabs`), então o relatório registra o erro e mantém o
  diagnóstico por regras. Em uma conta própria, basta habilitar o modelo no console do Bedrock.
- Na AWS, o equivalente gerenciado: alarme do CloudWatch em `HTTPCode_Target_5XX_Count` e
  `TargetResponseTime` do ALB, com `aws cloudwatch put-anomaly-detector`, disparando um SNS → Lambda que
  ajusta os pesos do listener (rollback automático sem servidor de monitoramento).

## Evidências
- [`evidencias-aulas/aula12-auto-rollback.txt`](../evidencias-aulas/aula12-auto-rollback.txt): canary 30% → crash → rollback automático
- [`evidencias-aulas/aula12-auto-rollback-tentativa1-bug.txt`](../evidencias-aulas/aula12-auto-rollback-tentativa1-bug.txt): 1ª execução, rollback falhou (bug corrigido, ver abaixo)
- [`evidencias-aulas/aula12-aiops-relatorio.md`](../evidencias-aulas/aula12-aiops-relatorio.md): relatório AIOps do incidente
- [`evidencias-aulas/aula12-proxy-incidente.jsonl`](../evidencias-aulas/aula12-proxy-incidente.jsonl): log JSON bruto

### Lição aprendida (postmortem curto)
Na 1ª simulação o rollback automático **falhou**: o `upstream.conf` tinha blocos `upstream`
estáticos e o `nginx -t` do reload exige resolver todos os hosts. Com `moodle-blue` parado, o
nome não resolvia e o proxy recusava a nova configuração, ou seja, o rollback quebrava justamente
quando era necessário. Correção: `resolver 127.0.0.11` + `proxy_pass http://$bg_backend:80`
(resolução na hora da requisição). A 2ª simulação fez o rollback em ~6 s.
