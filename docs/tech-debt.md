# Registro de Débito Técnico

Priorização: **impacto** (1-3) × **probabilidade** (1-3) → prioridade (alta ≥ 6, média 3-4, baixa ≤ 2).

| ID | Débito | Origem | Impacto | Prob. | Prioridade | Plano |
|---|---|---|---|---|---|---|
| TD-01 | Health check do Moodle é **raso** (só HTTP do Apache): não detecta banco fora | Chaos exp. 3 (aula 14) | 3 | 3 | **9 alta** | usar o health profundo (Moodle→PostgreSQL) no ALB/target group e no `auto-rollback.sh` |
| TD-02 | Blue/green compartilha o banco: upgrade de schema quebra o rollback instantâneo | Aula 11 | 3 | 2 | **6 alta** | snapshot do RDS antes de upgrade + expand/contract; documentado no runbook |
| TD-03 | Notificações em memória: perdidas a cada restart (visto no chaos exp. 2) | Aula 13 | 2 | 3 | **6 alta** | persistir em tabela no PostgreSQL ou DynamoDB |
| TD-04 | Pipelines dependem de credenciais temporárias do Learner Lab em secrets | Aulas 10/13 | 2 | 3 | **6 alta** | OIDC + role IAM em conta própria (não permitido no Lab) |
| TD-05 | Blue/green só local (nginx); AWS ainda usa uma EC2 com Recreate | Aula 11 | 2 | 2 | média 4 | ALB + 2 target groups com pesos (desenho em `deploy-strategies.md`) |
| TD-06 | AIOps não usa Bedrock (AccessDenied no Lab); diagnóstico só por regras | Aula 12 | 1 | 2 | baixa 2 | habilitar modelo em conta própria |
| TD-07 | Teste `test_gitignore_patterns` estoura o deadline do Hypothesis (200 ms) em máquina carregada | Aula 11 | 1 | 2 | baixa 2 | `@settings(deadline=None)` nesse teste |
| TD-08 | SSH (22) aberto para o deploy do GitHub Actions | Aulas 10/13 | 2 | 1 | baixa 2 | SSM Run Command ou runner self-hosted |
