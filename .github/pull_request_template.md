## O que muda
<!-- Resumo em 1-3 linhas. Título do PR no padrão Conventional Commits: feat(escopo): descrição -->

## Por que
<!-- Problema, issue ou débito técnico relacionado -->

## Como testei
<!-- Comandos executados e resultado (pytest, npm test, terraform plan, e2e.sh...) -->

## Checklist
- [ ] Título segue Conventional Commits (`feat|fix|docs|chore|refactor|test|ci|perf|build(escopo): ...`)
- [ ] Testes passando localmente
- [ ] Sem segredos, `.env`, `*.tfstate` ou chaves no diff
- [ ] `terraform plan` revisado (se mexeu em `terraform/`)
- [ ] Documentação/runbook atualizado (se mudou comportamento operacional)
- [ ] Plano de rollback descrito (se afeta deploy ou banco)

## Rollback
<!-- Como desfazer se der errado: rollback.sh, revert do commit, snapshot do RDS... -->
