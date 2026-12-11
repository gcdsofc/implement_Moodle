# Estratégias de Deploy do Moodle — Blue/Green e Canary (Aula 11)

## Problema
Hoje o deploy do Moodle na EC2 é **Recreate**: `docker compose up -d` derruba o
container antigo e sobe o novo. Durante o boot do Apache/PHP o site fica fora do ar,
e se a versão nova não subir, só resta corrigir ou refazer o deploy anterior.

## O que foi implementado (execução local)

```
                      ┌──────────────────────────┐
 usuário ──:8080──►   │ proxy (nginx)            │  nginx/runtime/upstream.conf
                      │ split_clients por peso   │  (gerado pelos scripts)
                      └──────┬─────────────┬─────┘
                             │             │
                     moodle-blue      moodle-green      ← mesma imagem base, versões diferentes
                             └──────┬──────┘
                              db (PostgreSQL 15) + volume moodledata (compartilhados)
```

| Arquivo | Função |
|---|---|
| `deploy/blue-green/docker-compose.yml` | db + `moodle-blue` + `moodle-green` + `proxy` |
| `deploy/blue-green/nginx/default.conf` | proxy reverso; header `X-Deploy-Color` mostra qual cor respondeu |
| `scripts/lib-bluegreen.sh` | geração do upstream, reload do nginx, health check e amostragem de tráfego |
| `scripts/blue-green-deploy.sh <cor> <imagem>` | sobe a cor ociosa, health check, troca 100% do tráfego e mantém a antiga viva |
| `scripts/canary.sh <cor> <pct>` | divide o tráfego (`0` aborta, `100` promove) |
| `scripts/rollback.sh` | volta para a cor anterior ou cancela o canary (só um reload do nginx) |
| `scripts/auto-rollback.sh` | (aula 12) rollback automático por SLO, ver `runbook-rollback-aiops.md` |

### Detalhes de projeto
- **Troca por `nginx -s reload`:** o nginx termina as requisições em andamento nos workers antigos, então ninguém recebe conexão recusada na troca.
- **Health check antes do tráfego:** a cor nova é testada de dentro do container (`curl localhost`). Se falhar, o script aborta e o tráfego **não sai** da cor ativa.
- **Canary com afinidade de sessão:** `split_clients` usa o cookie `MoodleSession` como chave. Usuário logado fica sempre na mesma cor (não alterna de versão no meio de um questionário). Anônimos são sorteados por requisição (`$request_id`).
- **Estado e auditoria:** `nginx/runtime/state` guarda a cor ativa e o canary; `history.log` registra cada troca.

## Resultado da execução (11/12/2026)
Saída completa em [`evidencias-aulas/aula11-bluegreen.txt`](../evidencias-aulas/aula11-bluegreen.txt).

| Passo | Resultado |
|---|---|
| Deploy inicial `blue = moodle:4.1-v1` | 20/20 requisições em blue |
| Deploy `green = moodle:4.1-v2` | health check OK; 20/20 em green |
| `rollback.sh` | 20/20 de volta em blue em ~10 s (sem pull/restart) |
| `canary.sh green 10` | 100 requisições: **blue=91, green=9** |
| `canary.sh green 50` | 100 requisições: **blue=48, green=52** |
| `canary.sh green 100` | 40/40 em green (promovido a ativo) |

## Desenho equivalente na AWS (próximo passo, não aplicado)
No Learner Lab o ELB é permitido, então o mesmo modelo vira:

```hcl
resource "aws_lb_target_group" "blue"  { port = 80 protocol = "HTTP" vpc_id = var.vpc_id
  health_check { path = "/login/index.php" matcher = "200-399" } }
resource "aws_lb_target_group" "green" { port = 80 protocol = "HTTP" vpc_id = var.vpc_id
  health_check { path = "/login/index.php" matcher = "200-399" } }

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.moodle.arn
  port = 80
  default_action {
    type = "forward"
    forward {
      target_group { arn = aws_lb_target_group.blue.arn  weight = var.peso_blue }   # 100 -> 90 -> 50 -> 0
      target_group { arn = aws_lb_target_group.green.arn weight = var.peso_green }  #   0 -> 10 -> 50 -> 100
      stickiness { enabled = true duration = 3600 }
    }
  }
}
```
Trocar os pesos = um PR com `terraform plan` revisado (GitOps da aula 10).
O ALB exige subnets públicas em **2 AZs**, que o módulo `networking` já cria.

## Limitações e riscos (Moodle)
- **Banco compartilhado:** blue e green usam o mesmo RDS. Se a versão nova do Moodle
  roda um *upgrade de schema* incompatível com a antiga, o rollback deixa de ser
  instantâneo. Para upgrades de versão do Moodle é preciso usar *expand-contract*
  (migrações compatíveis com as duas versões) ou uma janela de manutenção com snapshot do RDS.
- **moodledata compartilhado:** os caches em disco são comuns. Depois de trocar de
  versão, purgar caches (`php admin/cli/purge_caches.php`).
- **Custo:** em Blue/Green real, as duas cores rodam ao mesmo tempo (o dobro de EC2
  durante a janela de deploy).
- **Validação local:** como a instalação do Moodle não foi concluída nos containers de
  teste, o health check aceita `302/303` (redirecionamento para `install.php`). Em
  produção, o health check deve ser `/login/index.php` respondendo `200`.
