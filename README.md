# NF-e Inbox

Importação de NF-e modelo 55 no **Salesforce Sales Cloud**: XML → fornecedor, nota e itens → conferência → aprovação.

Funciona sem conta externa, certificado digital ou API paga.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

## Pré-requisitos

- [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`)
- Uma org Developer Edition ou sandbox

**Não precisa de `npm install`** — só a CLI `sf`.

## Quick start

```bash
git clone https://github.com/Kyson8/nfe-inbox.git
cd nfe-inbox
sf org login web --alias nfe-de --set-default
sf project deploy start --source-dir force-app --target-org nfe-de
sf org assign permset --name Nfe_Inbox_User --target-org nfe-de
sf apex run test --tests NfeInboxTest --tests NfeReviewTest --result-format human --wait 10 --target-org nfe-de --code-coverage
```

Opcional, para testar aprovação acima de R$ 5.000,00:

```bash
sf org assign permset --name Nfe_Inbox_Diretor --target-org nfe-de
```

### CNPJ da empresa

O pacote cria `NfeInboxSettings.Default` com `CompanyCNPJ__c = 11222333000181` (fictício, usado
pelos exemplos). Antes de importar XMLs reais, troque em **Setup → Custom Metadata Types → NF-e
Inbox Settings → Manage Records → Default** pelo CNPJ da sua empresa. A importação rejeita uma
NF-e cujo `dest/CNPJ` seja diferente do configurado.

> **Atenção:** o registro `Default` está versionado no repositório. Um novo
> `sf project deploy start --source-dir force-app` sobrescreve o CNPJ configurado de volta para
> `11222333000181`. Reaplique o valor depois de cada deploy (ou remova o registro do seu fluxo de
> deploy). Depois de trocar para o CNPJ real, os XMLs de exemplo deixam de ser aceitos — use um XML
> próprio ou ajuste o `<dest>` deles.

### Na UI

1. **Iniciador de Aplicativos → Importar NF-e**
2. Selecione `examples/nfe-exemplo.xml` — ou vários arquivos `examples/nfe-teste-*.xml`
3. Confira a prévia e clique em **Importar NF-e**
4. Abra a nota e use **Conferência da NF-e** para iniciar a conferência, aprovar, rejeitar ou comparar com um pedido de compra

Os XMLs de exemplo são fictícios e endereçados à empresa de teste `11222333000181`. A lista das notas fica na aba **Notas Fiscais NF-e**.

Para abrir a tela direto pela CLI:

```bash
sf org open --target-org nfe-de --path lightning/n/Importar_NFe
```

### Fluxo na tela

**Prévia antes de importar.** O XML é lido, mas nada é criado até você clicar em **Importar NF-e**.

![Prévia da NF-e](docs/screenshots/01-previa.png)

**Em conferência.** Depois de **Iniciar conferência**, aparecem as decisões **Aprovar** e **Rejeitar**. A nota ainda pode ser comparada com um pedido de compra.

![Conferência da NF-e](docs/screenshots/02-conferencia.png)

**Aprovada.** O autor e a data ficam registrados. A nota fica bloqueada para edição e o pedido não pode mais ser trocado.

![NF-e aprovada](docs/screenshots/03-aprovada.png)

**Rejeitada.** O motivo é exibido na nota, que também fica bloqueada para edição.

![NF-e rejeitada com motivo](docs/screenshots/04-rejeitada.png)

**Reimportação.** A mesma chave de acesso não cria uma segunda nota; o app oferece abrir a nota existente.

![Reimportação detectada](docs/screenshots/05-reimportacao.png)

## Aprovação, alçada e pedido de compra

- **Iniciar conferência** está disponível para notas Recebidas ou Com divergência e move a nota para Em conferência.
- **Aprovar** só funciona em Em conferência, sem divergência de valores.
- **Rejeitar** exige motivo e só aparece depois de iniciar a conferência.
- Acima de R$ 5.000,00 a aprovação exige a custom permission `Nfe_Inbox_Diretoria` (permission set `Nfe_Inbox_Diretor`).
- As mesmas regras são validadas no banco por validation rules — valem também para edição em massa, API e Data Loader.
- Os campos importados da NF-e e os itens ficam imutáveis; uma nota Aprovada ou Rejeitada fica bloqueada para qualquer edição.
- Notas entram somente pela importação do XML; a criação manual e a edição dos itens depois da decisão ficam bloqueadas.
- A **conferência com pedido de compra** compara código do produto, quantidade e preço unitário (tolerância de 2%). Ela é um aviso amarelo: não altera o status nem bloqueia a aprovação.
- O vínculo e o resultado da conferência do pedido são gravados pelo botão **Vincular e conferir**; `PurchaseOrder__c` e `PurchaseOrderCheck__c` não são editáveis diretamente pelo usuário do inbox.
- Depois de aprovada ou rejeitada, a nota fica bloqueada para edição, inclusive do pedido de compra e dos campos de auditoria.

Para testar, crie um **Pedido de Compra** na aba própria, com o mesmo fornecedor e os itens. Na nota, escolha o pedido em **Conferência com pedido de compra** e clique em **Vincular e conferir**. Compras com frete, desconto ou quantidade diferentes do pedido aparecem detalhadas na mensagem.

![Pedidos do mesmo fornecedor disponíveis para a nota](docs/screenshots/06-pedido.png)

### List views e painel

A aba **Notas Fiscais NF-e** traz as list views **Com divergência**, **Aguardando conferência** e
**Importadas hoje**. A aba **Painel NF-e** mostra totais, valor pendente, divergências, tempo médio
de aprovação, top fornecedores e as últimas notas divergentes.

## Importação por e-mail (opcional)

A classe `NfeInboxEmailHandler` implementa `Messaging.InboundEmailHandler`: para cada anexo `.xml`,
chama o mesmo serviço de importação e devolve um resumo. Ela não vem ligada a um endereço: crie em
**Configuração → Serviços de E-mail** um serviço que use essa classe Apex, escolha como usuário de
execução (Run As User) alguém com o permission set `Nfe_Inbox_User`, restrinja os remetentes
autorizados e divulgue o endereço gerado. As classes usam user mode: sem essas permissões a
importação falha. Sem o serviço, o fluxo normal de upload continua sendo o caminho.

## Testes

```bash
sf apex run test --tests NfeInboxTest --tests NfeReviewTest --result-format human --wait 10 --target-org nfe-de --code-coverage
```

Cobrem importação, idempotência, fornecedor, destinatário, divergência, validação da chave e do protocolo, prévia,
anexo XML, aprovação, rejeição, alçada por valor, bloqueio de edição direta, comparação com pedido,
painel, handler de e-mail e importação por usuário padrão com o permission set.

Última execução local: **50 testes passando, 96% de cobertura**.

## Estrutura

| Peça | Papel |
|---|---|
| `NfeXmlParser` | Lê e valida o XML da NF-e |
| `NfeInvoiceService` / `NfeInvoiceController` | Prévia, importação, anexo do XML original e resultado |
| `NfeInvoiceReviewService` / `NfeInvoiceReviewController` | Conferência, aprovação, rejeição e pedido de compra |
| `NfeDashboardController` | Indicadores do painel |
| `NfeInboxEmailHandler` | Importação por anexo de e-mail |
| `nfeInvoiceUpload` | Tela de upload, prévia e lote |
| `nfeInvoiceReview` | Componente da página da nota |
| `nfeDashboard` | Painel de indicadores |
| `NfeInvoice__c` / `NfeInvoiceItem__c` | Nota e itens |
| `PurchaseOrder__c` / `PurchaseOrderItem__c` | Pedido de compra e itens |
| `Nfe_Inbox_User` / `Nfe_Inbox_Diretor` | Permissões padrão e de alçada |
| `validationRules` | Bloqueiam transições inválidas fora da tela |
| `examples/` | XMLs fictícios para teste |

## Contribuir / segurança

Ver [CONTRIBUTING.md](CONTRIBUTING.md) e [SECURITY.md](SECURITY.md).

Issues: https://github.com/Kyson8/nfe-inbox/issues

## Fora do v1

- Emitir, cancelar, manifestar ou validar NF-e na SEFAZ; certificado digital.
- Calcular impostos, fazer SPED, contas a pagar ou conciliação contábil.
- NFS-e, NFC-e e CT-e.
- Aprovação em várias etapas, portal externo, OCR e AppExchange.
- O pedido de compra é comparado por código de produto, quantidade exata e preço; não entende lotes, substituições ou unidades diferentes.
- Importação em lote sequencial, limite de 750 KB por arquivo e painel sobre as 5.000 notas mais recentes.
- A importação por e-mail precisa ser ligada manualmente a um Email Service no Setup.

A comparação de valores da nota é entre a soma dos `vProd` dos itens e o `ICMSTot/vProd`, não com o `vNF`. Frete, seguro, desconto e outras despesas compõem o `vNF` e não devem marcar uma nota legítima como divergente.

Nunca use XMLs reais com dados pessoais nos testes nem no repositório. O XML de exemplo é fictício.

## Licença

[MIT](LICENSE)
