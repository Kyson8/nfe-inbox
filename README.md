# NF-e Inbox

Importe XMLs de NF-e (modelo 55) para o Salesforce, conferir os valores, aprovar ou rejeitar a nota e comparar a compra com o pedido de compra do fornecedor.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

## O que faz

- Upload de um XML ou de vários XMLs de NF-e modelo 55 por uma aba do Lightning.
- Prévia antes de importar no caso de um arquivo: fornecedor, número, itens, totais e aviso de duplicidade.
- Cria ou reaproveita o fornecedor (Account) pelo CNPJ; cria a nota (`NfeInvoice__c`) e os itens (`NfeInvoiceItem__c`).
- Valida chave de acesso (44 dígitos e dígito verificador), chave do protocolo e modelo 55; bloqueia duplicidade pela chave.
- Guarda o XML original como arquivo anexado à nota e mostra quem importou e quando.
- Marca **Com divergência** quando a soma dos `vProd` dos itens não confere com o `vProd` da nota.
- Conferência, aprovação e rejeição com motivo na página da nota.
- Vincula um pedido de compra do mesmo fornecedor e compara quantidades e preços, com tolerância de 2% no preço.
- Três list views prontas, painel de indicadores e um `InboundEmailHandler` opcional para anexos XML.

Não precisa de conta externa, certificado digital, API paga ou `npm install`.

## Pré-requisitos

- [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`)
- Uma Developer Edition ou sandbox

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

O permission set `Nfe_Inbox_User` libera as abas **Importar NF-e**, **Notas Fiscais NF-e**,
**Pedidos de Compra** e **Painel NF-e**.

## Como usar

### Importar

No **Iniciador de Aplicativos** (App Launcher), abra **Importar NF-e**. Selecione um XML ou vários
(`examples/nfe-teste-*.xml`). No caso de um arquivo aparece uma prévia antes de importar; com vários,
cada arquivo recebe um resultado na lista do lote. O resultado mostra o selo do status, o arquivo, a
chave de acesso, os valores, a tabela de itens e, quando é o caso, a diferença de valores e o link
para abrir a nota.

Além dos indicadores, a aba **Painel NF-e** mostra top fornecedores por valor e as últimas notas
divergentes.

List views disponíveis na aba **Notas Fiscais NF-e**: **Com divergência**, **Aguardando conferência**
e **Importadas hoje**.

### Conferir, aprovar e rejeitar

Abra uma nota e use o componente **Conferência da NF-e** na página do registro:

- **Iniciar conferência**: move de Recebida para Em conferência.
- **Aprovar**: disponível em Em conferência, sem divergência de valores.
- **Rejeitar**: ainda em Recebida, Em conferência ou Com divergência; exige um motivo.
- Aprovação acima de R$ 5.000,00 exige a permissão `Nfe_Inbox_Diretoria`, concedida pelo permission
  set `Nfe_Inbox_Diretor`.
- Uma nota `WithDivergence` não pode ser aprovada enquanto a divergência existir.

### Pedido de compra

Crie um **Pedido de Compra** na aba própria, com o mesmo fornecedor e seus itens. Na página da NF-e,
escolha o pedido em **Conferência com pedido de compra** e clique em **Vincular e conferir**. O app
compara código do produto, quantidade e preço unitário: quantidade diferente, preço fora da
tolerância de 2%, item da nota fora do pedido e item do pedido ausente na nota são listados no
resultado. O último resultado fica salvo em `PurchaseOrderCheck__c`.

Há dois pedidos de exemplo na org de desenvolvimento, um para cada nota já importada.

### Importação por e-mail (opcional)

A classe `NfeInboxEmailHandler` implementa `Messaging.InboundEmailHandler`: para cada anexo `.xml`,
chama o mesmo serviço de importação e devolve um resumo. Ela não vem ligada a um endereço: crie em
**Configuração → Serviços de E-mail** um serviço que use essa classe Apex e divulgue o endereço
gerado. Sem isso, o fluxo normal de upload continua sendo o caminho.

## Modelo de dados

| Objeto | Papel | Campos principais |
|---|---|---|
| `NfeInvoice__c` | Nota de entrada | `AccessKey__c` (única), `Supplier__c`, `Number__c`, `Series__c`, `IssueDate__c`, `TotalAmount__c` (vNF), `ProductsTotal__c` (vProd), `Status__c`, `DivergenceReason__c`, `RejectionReason__c`, `ApprovedAt__c`, `ApprovedBy__c`, `PurchaseOrder__c`, `PurchaseOrderCheck__c`, `XmlFileName__c` |
| `NfeInvoiceItem__c` | Item da nota | `Invoice__c` (Master-Detail), `ProductCode__c`, `Description__c`, `Ncm__c`, `Cfop__c`, `Unit__c`, `Quantity__c`, `UnitPrice__c`, `LineTotal__c` |
| `PurchaseOrder__c` | Pedido de compra | `Supplier__c`, `Status__c` (Aberto/Fechado), `OrderDate__c`, `TotalAmount__c` |
| `PurchaseOrderItem__c` | Item do pedido | `PurchaseOrder__c` (Master-Detail), `ProductCode__c`, `Description__c`, `Quantity__c`, `UnitPrice__c`, `LineTotal__c` |
| `Account` | Fornecedor | `CNPJ__c` (External ID único, somente dígitos) |

Status da nota: `Received` (Recebida), `UnderReview` (Em conferência), `Approved` (Aprovada),
`WithDivergence` (Com divergência) e `Rejected` (Rejeitada). A importação define `Received` ou
`WithDivergence`.

## O que o MVP não faz

- Não emite, cancela, manifesta nem valida a NF-e na SEFAZ e não usa certificado digital.
- Não calcula impostos, não faz SPED e não substitui o ERP ou o contador.
- Não lê NFS-e, NFC-e ou CT-e.
- Não aceita emitente com CPF: o fornecedor é identificado por CNPJ.
- O pedido de compra é comparado por código de produto; não entende substituições, lotes ou unidades
  diferentes. A tolerância é fixa em 2%.
- A importação por e-mail precisa ser ligada manualmente a um Email Service no Setup; não há
  roteamento de resposta nem leitura de XML em PDF/imagem.
- A importação em lote é sequencial e aceita até 750 KB por arquivo. O painel olha no máximo as 5.000
  notas mais recentes.

A comparação de valores da nota é entre a soma dos `vProd` dos itens e o `ICMSTot/vProd`, não com o
`vNF`. Frete, seguro, desconto e outras despesas compõem o `vNF` e não devem marcar uma nota legítima
como divergente. Os XMLs de `examples/` incluem os dois casos.

Nunca use XMLs reais com dados pessoais nos testes nem no repositório. O XML de exemplo é fictício.

## Estrutura

| Peça | Onde |
|---|---|
| Leitura e validação do XML | `force-app/main/default/classes/NfeXmlParser.cls` |
| Importação, prévia e anexo XML | `force-app/main/default/classes/NfeInvoiceService.cls` |
| Entrada usada pelo LWC de upload | `force-app/main/default/classes/NfeInvoiceController.cls` |
| Conferência, aprovação, rejeição e pedido | `force-app/main/default/classes/NfeInvoiceReviewService.cls` |
| Indicadores do painel | `force-app/main/default/classes/NfeDashboardController.cls` |
| Importação por e-mail | `force-app/main/default/classes/NfeInboxEmailHandler.cls` |
| Tela de importação | `force-app/main/default/lwc/nfeInvoiceUpload/` |
| Conferência na página da nota | `force-app/main/default/lwc/nfeInvoiceReview/` |
| Painel | `force-app/main/default/lwc/nfeDashboard/` |
| Página da nota (org default) | `force-app/main/default/flexipages/NfeInvoice_Record_Page.flexipage-meta.xml` |
| Permissões | `force-app/main/default/permissionsets/` e `customPermissions/` |
| List views | `force-app/main/default/objects/NfeInvoice__c/listViews/` |
| Abas | `force-app/main/default/tabs/` |
| XMLs fictícios | `examples/` |
| Guia do projeto | `AGENTS.md` |

## Testes

```bash
sf apex run test --tests NfeInboxTest --tests NfeReviewTest --result-format human --wait 10 --target-org nfe-de --code-coverage
```

Cobrem importação, idempotência, fornecedor, divergência, validação da chave e do protocolo, prévia,
anexo XML, aprovação, rejeição, alçada por valor, comparação com pedido, painel e o handler de
e-mail. Última execução local: 20 testes passando, 91% de cobertura.

## Licença

[MIT](LICENSE)
