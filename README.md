# NF-e Inbox

Importe XMLs de NF-e (modelo 55) para o Salesforce e transforme cada nota em um registro estruturado, com fornecedor, itens, valores e situação de conferência.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

## O que faz

- Upload de um XML de NF-e modelo 55 por uma aba do Lightning.
- Lê fornecedor, número, série, data de emissão, itens e totais.
- Cria ou reaproveita o fornecedor (Account) pelo CNPJ.
- Cria a nota (`NfeInvoice__c`) e os itens (`NfeInvoiceItem__c`).
- Valida a chave de acesso (44 dígitos e dígito verificador) e a chave do protocolo.
- Bloqueia duplicidade: reimportar a mesma nota não cria outro registro.
- Marca **Com divergência** quando a soma dos `vProd` dos itens não confere com o `vProd` da nota.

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
sf apex run test --tests NfeInboxTest --result-format human --wait 10 --target-org nfe-de
```

Na org, abra o **Iniciador de Aplicativos** (App Launcher), procure **Importar NF-e**, selecione
[`examples/nfe-exemplo.xml`](examples/nfe-exemplo.xml) e clique em **Importar NF-e**.
O XML de exemplo é fictício. A lista das notas fica na aba **Notas Fiscais NF-e**.

Há mais 19 XMLs numerados em [`examples/`](examples/README.md), incluindo casos com frete e duas
notas propositalmente divergentes.

A primeira importação deixa a nota com status **Recebida**. Para ver a divergência, altere o
`vProd` de um item sem alterar o `ICMSTot/vProd` e importe um XML com outra chave de acesso.

## Modelo de dados

| Objeto | Papel | Campos principais |
|---|---|---|
| `NfeInvoice__c` | Nota de entrada | `AccessKey__c` (única), `Supplier__c`, `Number__c`, `Series__c`, `IssueDate__c`, `TotalAmount__c` (vNF), `ProductsTotal__c` (vProd), `Status__c`, `DivergenceReason__c` |
| `NfeInvoiceItem__c` | Item da nota | `Invoice__c` (Master-Detail), `ProductCode__c`, `Description__c`, `Ncm__c`, `Cfop__c`, `Unit__c`, `Quantity__c`, `UnitPrice__c`, `LineTotal__c` |
| `Account` | Fornecedor | `CNPJ__c` (External ID único, somente dígitos) |

Status: `Received` (Recebida), `UnderReview` (Em conferência), `Approved` (Aprovada) e
`WithDivergence` (Com divergência). A importação define `Received` ou `WithDivergence`.

## O que o MVP não faz

- Não emite, cancela, manifesta nem valida a NF-e na SEFAZ e não usa certificado digital.
- Não calcula impostos, não faz SPED e não substitui o ERP ou o contador.
- Não lê NFS-e, NFC-e ou CT-e.
- Não tem aprovação por alçada, envio por e-mail nem leitura de PDF/OCR.
- Não aceita emitente com CPF: o fornecedor é identificado por CNPJ.
- A divergência é uma sinalização; não existe fluxo automático de correção.

A comparação de valores é entre a soma dos `vProd` dos itens e o `ICMSTot/vProd`, não com o
`vNF`. Frete, seguro, desconto e outras despesas compõem o `vNF` e não devem marcar uma nota
legítima como divergente.

Nunca use XMLs reais com dados pessoais nos testes nem no repositório. O XML de exemplo é
fictício.

## Estrutura

| Peça | Onde |
|---|---|
| Leitura e validação do XML | `force-app/main/default/classes/NfeXmlParser.cls` |
| Criação da nota, itens e fornecedor | `force-app/main/default/classes/NfeInvoiceService.cls` |
| Entrada usada pelo LWC | `force-app/main/default/classes/NfeInvoiceController.cls` |
| Tela de importação | `force-app/main/default/lwc/nfeInvoiceUpload/` |
| Objetos e campos | `force-app/main/default/objects/` |
| Permissão | `force-app/main/default/permissionsets/Nfe_Inbox_User.permissionset-meta.xml` |
| Abas | `force-app/main/default/tabs/` |
| XML fictício | `examples/nfe-exemplo.xml` |
| Guia do projeto | `AGENTS.md` |

## Testes

```bash
sf apex run test --tests NfeInboxTest --result-format human --wait 10 --target-org nfe-de --code-coverage
```

Os testes cobrem importação válida, idempotência, reutilização do fornecedor por CNPJ,
divergência de totais, chave de acesso inválida, modelo diferente de 55, protocolo divergente,
XML inválido e o caminho de erro do controller.

## Licença

[MIT](LICENSE)
