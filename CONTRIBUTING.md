# Como contribuir

## Fluxo
1. Crie uma branch a partir da `main`: `feature/<assunto>`, `fix/<assunto>` ou `chore/<assunto>`.
2. Commits pequenos no padrão **Conventional Commits**:
   `feat(deploy): canary com afinidade de sessão` · `fix(proxy): resolver DNS em tempo de requisição` · `docs: runbook de rollback`.
3. Abra um Pull Request preenchendo o template (o que muda, por que, como testou, rollback).
4. O workflow **pr-governance** valida título, segredos no diff e tamanho do PR; os demais workflows rodam testes, lint e `terraform plan`.
5. Merge só com CI verde e aprovação do CODEOWNER. Push direto na `main` é bloqueado (branch protection).

## Rodar localmente
```bash
python -m pytest tests/ -q                                  # testes de propriedade do repositório
cd services/moodle-notifications && npm test                # microserviço
docker compose -f deploy/blue-green/docker-compose.yml up -d
scripts/blue-green-deploy.sh green <imagem>                 # deploy sem downtime
scripts/chaos/chaos.sh all                                  # experimentos de caos (somente local)
```

## Regras
- **Nunca** commitar `.env`, `*.tfstate`, `*.pem`/chaves ou credenciais AWS. O `.gitignore` e o pr-governance ajudam, mas a responsabilidade é de quem abre o PR.
- Mudança em `terraform/` exige o `terraform plan` revisado no PR.
- Mudança em deploy/banco exige plano de rollback no PR.
- Débito técnico conhecido vai para [`docs/tech-debt.md`](docs/tech-debt.md) (não fica só em comentário `TODO`).
