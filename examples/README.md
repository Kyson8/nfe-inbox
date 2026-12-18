# XMLs de teste

Todos os arquivos são fictícios, usam o mesmo fornecedor de exemplo
(`Fornecedor Exemplo Ltda`, CNPJ `12345678000195`) e têm chaves de acesso próprias e válidas.
O destinatário de todos é a `Empresa Exemplo Ltda`, CNPJ `11222333000181`, que é o valor padrão
de `NfeInboxSettings.Default.CompanyCNPJ__c`.

| Arquivos | Conteúdo | Resultado esperado na importação |
|---|---|---|
| `nfe-exemplo.xml` | NF-e número 1234, 2 itens, total R$ 60,00 | Recebida |
| `nfe-teste-01.xml` a `nfe-teste-15.xml` | NF-es 1235 a 1249; o segundo item aumenta de 1 a 15 unidades | Recebida |
| `nfe-teste-16.xml` e `nfe-teste-17.xml` | NF-es 1250 e 1251; têm R$ 10,00 de frete, então o `vNF` é maior que o `vProd` | Recebida — frete não é divergência |
| `nfe-teste-18.xml` e `nfe-teste-19.xml` | NF-es 1252 e 1253; soma dos itens R$ 70,00 contra `vProd` R$ 60,00 | Com divergência |

Os XMLs têm chaves de acesso únicas: importar um não bloqueia os demais. Reimportar o mesmo
arquivo devolve a nota existente, sem duplicar.
