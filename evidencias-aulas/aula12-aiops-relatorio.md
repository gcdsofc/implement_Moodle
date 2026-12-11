# Relatório AIOps — Moodle blue/green

Janelas de 15s · linha de base por z-score (limite 3.0) · SLO de erro 5%

| Janela | Req | Erro 5xx | p95 (ms) | Cores (req/5xx) | Anomalia |
|---|---:|---:|---:|---|---|
| 08:34:00 | 17 | 0% | 15 | blue 6/0, green 11/0 |  |
| 08:34:15 | 16 | 0% | 9 | blue 3/0, green 13/0 |  |
| 08:34:30 | 15 | 0% | 9 | blue 6/0, green 9/0 |  |
| 08:34:45 | 10 | 0% | 7 | blue 3/0, green 7/0 |  |
| 08:35:00 | 12 | 8% | 7 | blue 5/1, green 7/0 | ⚠️ erro 8% > SLO 5% |
| 08:35:15 | 7 | 14% | 3998 | blue 1/1, green 6/0 | ⚠️ erro 14% > SLO 5%; latência p95 z=159.5 (base 10) |
| 08:35:30 | 4 | 75% | 3984 | blue 3/3, green 1/0 | ⚠️ erro 75% > SLO 5%; latência p95 z=159.0 (base 10) |
| 08:35:45 | 4 | 50% | 4004 | blue 2/2, green 2/0 | ⚠️ erro 50% > SLO 5%; latência p95 z=159.8 (base 10) |
| 08:36:00 | 5 | 20% | 3884 | blue 1/1, green 4/0 | ⚠️ erro 20% > SLO 5%; latência p95 z=155.0 (base 10) |
| 08:36:15 | 20 | 0% | 19 | green 20/0 |  |
| 08:36:30 | 14 | 0% | 8 | green 14/0 |  |
| 08:36:45 | 6 | 0% | 31 | green 6/0 |  |

## Diagnóstico (regras)

**Causa provável:** Os erros 5xx estão concentrados na cor **blue** (8/12 req nas janelas anômalas); a outra cor não apresenta erros. Indica falha na versão nova (container fora do ar/crash ou bug), não no banco compartilhado.

**Ação sugerida:** Executar `scripts/rollback.sh` (runbook R1: falha da versão nova).

## Análise do Amazon Bedrock (amazon.nova-lite-v1:0)

(Bedrock indisponível: aws: [ERROR]: An error occurred (AccessDeniedException) when calling the Converse operation: User: arn:aws:sts::905418248096:assumed-role/voclabs/user5368003=Gabriel_Carneiro_da_Silva is not authorized to perform: bedrock:InvokeModel on resource: arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-lite-v1:0 because no identity-based policy allows the bedrock:InvokeModel action)
