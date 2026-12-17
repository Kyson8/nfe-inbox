# Contribuir

1. Fork e clone o repositório
2. Crie uma branch a partir de `main`
3. Faça deploy numa Developer Edition e rode os testes:

```bash
sf project deploy start --source-dir force-app --target-org <sua-org>
sf org assign permset --name Nfe_Inbox_User --target-org <sua-org>
sf apex run test --tests NfeInboxTest --tests NfeReviewTest --wait 10 --target-org <sua-org>
```

4. Abra um Pull Request descrevendo o que mudou e por quê

Não envie XML real, CNPJ/CPF real, `.sf/`, `.sfdx/` nem credenciais no PR.
Use somente os XMLs fictícios de `examples/` ou crie os seus com dados inventados.
