# NF-e Inbox — guia do projeto

Guia versionado deste repositório, para pessoas e agentes de código. Leia antes de mexer no projeto. Se o código e este guia discordarem, alinhe os dois antes de seguir.

## Produto

**NF-e Inbox** transforma XMLs de NF-e (modelo 55) recebidos de fornecedores em notas e itens estruturados no Salesforce, prontos para conferência e aprovação de compras.

- **Público:** empresas que usam o Salesforce para comprar e aprovar despesas indiretas e ainda recebem XML de fornecedor por e-mail.
- **Ganho:** elimina redigitação e erros de valor, bloqueia nota duplicada e deixa rastro do status e das divergências.
- **Limite:** não é ERP nem emissor de NF-e. A escrituração fiscal continua no ERP/contador.

## Escopo v1 (MVP)

- Upload de um ou vários XMLs em LWC, em pt-BR, com prévia para um arquivo e fila de resultados para lote.
- Ler NF-e modelo 55 (`nfeProc` ou `NFe`): fornecedor, número, série, emissão, itens e totais.
- Criar ou reutilizar o fornecedor (Account) pelo CNPJ.
- Criar `NfeInvoice__c` e `NfeInvoiceItem__c`; guardar a chave de acesso.
- Rejeitar chave de acesso inválida e XML de outro tipo com mensagem clara.
- Não duplicar nota: a chave de acesso é única; reimportar devolve a nota existente.
- Marcar **Com divergência** se a soma dos `vProd` dos itens não bater com o `ICMSTot/vProd` da nota.
- Status: Recebida, Em conferência, Aprovada e Com divergência. A importação define Recebida ou Com divergência.
- Guardar o XML original como anexo da nota e mostrar arquivo, autor e data da importação.
- Conferência, aprovação e rejeição com motivo; alçada acima de R$ 5.000 exige `Nfe_Inbox_Diretoria`.
- Comparação com pedido de compra: quantidade, preço (tolerância de 2%) e itens fora do pedido.
- List views Com divergência, Aguardando conferência e Importadas hoje; painel de indicadores.
- Handler `NfeInboxEmailHandler` para anexos XML; ligar a um Email Service no Setup é configuração manual.

## Fora do escopo (não fazer sem pedido)

- Emitir, cancelar, manifestar ou validar NF-e na SEFAZ; certificado digital.
- Calcular impostos, fazer SPED, contas a pagar, boleto, PIX ou conciliação contábil.
- NFS-e, NFC-e, CT-e ou outros documentos.
- Portal externo, aprovação em várias etapas e emissão de nota fiscal.
- IA/Agentforce, OCR e AppExchange packaging.

## Modelo de dados

| API name | Papel | Campos-chave |
|---|---|---|
| `NfeInvoice__c` | Nota de entrada | `AccessKey__c` (44 dígitos, único/External ID), `Supplier__c` (Account), `Number__c`, `Series__c`, `IssueDate__c`, `TotalAmount__c` (vNF), `ProductsTotal__c` (vProd), `Status__c`, `DivergenceReason__c`, `RejectionReason__c`, `ApprovedAt__c`, `ApprovedBy__c`, `PurchaseOrder__c`, `PurchaseOrderCheck__c`, `XmlFileName__c` |
| `NfeInvoiceItem__c` | Item da nota | `Invoice__c` (Master-Detail), `ProductCode__c`, `Description__c`, `Ncm__c`, `Cfop__c`, `Unit__c`, `Quantity__c`, `UnitPrice__c`, `LineTotal__c` |
| `PurchaseOrder__c` | Pedido de compra | `Supplier__c`, `Status__c` (Open/Closed), `OrderDate__c`, `TotalAmount__c` |
| `PurchaseOrderItem__c` | Item do pedido | `PurchaseOrder__c` (Master-Detail), `ProductCode__c`, `Quantity__c`, `UnitPrice__c`, `LineTotal__c` |
| `Account` | Fornecedor | `CNPJ__c` (texto, External ID, só dígitos) |

Rótulos e mensagens em pt-BR; API names em inglês. Ajustes de modelagem são bem-vindos antes do primeiro deploy.

## Regras de implementação

- Usar Apex, LWC e Flow nativos. Sem bibliotecas externas. `with sharing` por padrão.
- Parser em Apex usando DOM e o namespace `http://www.portalfiscal.inf.br/nfe`. Aceitar `<nfeProc>` e `<NFe>`.
- Chave de acesso: 44 dígitos; validar o dígito verificador (módulo 11). Se houver `protNFe/infProt/chNFe`, ela tem que bater com `infNFe@Id`.
- Se existir `protNFe`, o protocolo precisa ter `infProt/cStat = 100`; NF-e cancelada ou denegada é rejeitada.
- O destinatário (`dest/CNPJ`) precisa ser igual a `NfeInboxSettings__mdt.CompanyCNPJ__c` (registro `Default`); o valor padrão dos exemplos é `11222333000181`.
- Idempotência pela chave: sem duplicar nota nem criar Account repetida pelo CNPJ.
- A divergência não descarta a nota: registra o motivo e deixa o status Com divergência. Só uma nota Em conferência, sem divergência, pode ser aprovada.
- Recebida e Com divergência só entram em Em conferência; Aprovar e Rejeitar só ficam disponíveis nesse estado. A divergência bloqueia a aprovação, mas permite a rejeição.
- Aprovação acima de R$ 5.000,00 exige `FeatureManagement.checkPermission('Nfe_Inbox_Diretoria')` (permission set `Nfe_Inbox_Diretor`).
- As transições de status também são protegidas por validation rules no objeto, para edição direta/API não pular o fluxo nem a alçada.
- Todos os campos importados da nota (`TotalAmount__c`, `DivergenceReason__c`, `ProductsTotal__c`, etc.) e os itens ficam imutáveis; `Approved` e `Rejected` são status finais e bloqueiam qualquer edição na nota.
- Só `NfeInvoiceService.importXml` cria `NfeInvoice__c`; a criação manual é bloqueada e o permission set não dá Create na nota nem nos itens. Itens importados são imutáveis.
- `HasOpenDivergence__c` (checkbox) marca divergência em aberto; é ligado na importação, permanece ligado ao iniciar conferência e só pode ser desligado ao rejeitar. Não usar status para contar divergência.
- Comparação de pedido: quantidade deve ser igual; preço aceita tolerância de 2%; itens só de um lado são listados. O resultado fica em `PurchaseOrderCheck__c`.
- `PurchaseOrder__c` e `PurchaseOrderCheck__c` são somente leitura no permission set; apenas `linkPurchaseOrder` grava esses campos, com update controlado.
- Nada de callout no parser. Se um dia houver SEFAZ, será outro serviço.
- Cuidado com heap e CPU do Apex: um XML de NF-e é grande; testar com fixture realista, sem carregar arquivo gigante.
- LWC simples: upload, resultado do processamento e link para a nota. Sem componente genérico nem framework.

## Critérios de aceite

1. XML fictício válido cria 1 `NfeInvoice__c`, os itens e o fornecedor; aparece o total.
2. Reimportar o mesmo XML não cria segundo registro.
3. Chave com DV errado é rejeitada com mensagem em pt-BR.
4. Soma dos itens diferente do `vProd` da nota fica `Com divergência` com motivo.
5. XML que não é NF-e modelo 55 é rejeitado sem erro genérico.
6. Testes Apex dos fluxos acima passam com `sf apex run test`.

## Regras para quem mexe no repositório

- Ler este guia, o README e o `git status` antes de começar.
- Fazer o menor diff que resolve; não adicionar features fora do escopo sem pedido.
- Nunca commitar XML real, CNPJ/CPF real, `.sf/`, `.sfdx/`, `.env`, token ou certificado. Fixtures de teste devem ser fictícias.
- Não misturar metadados de outro projeto na mesma org. A org-alvo precisa estar limpa antes do deploy.
- Rodar os testes Apex antes de concluir.

## Comandos

```bash
sf project deploy start --source-dir force-app --target-org <alias>
sf org assign permset --name Nfe_Inbox_User --target-org <alias>
sf org assign permset --name Nfe_Inbox_Diretor --target-org <alias>  # opcional
sf apex run test --tests NfeInboxTest --tests NfeReviewTest --result-format human --wait 10 --target-org <alias> --code-coverage
```

## Status

Implementado e implantado na Developer Edition de desenvolvimento. Testes Apex: `NfeInboxTest` e
`NfeReviewTest` (50 testes, 96% de cobertura na última execução). A aprovação por alçada usa custom
permission; o Email Service precisa ser criado no Setup para o handler de e-mail receber mensagens.
Os testes incluem um usuário padrão com `Nfe_Inbox_User`; as classes estão em API 68, que aplica
user mode por padrão. O permission set não dá exclusão aos objetos do fluxo.
