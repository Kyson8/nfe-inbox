# Segurança

- **Nunca** abra issue ou PR com XML real, CNPJ/CPF real, `.pem`, `.p12`, `.sf/`, `.sfdx/` ou credenciais.
- Os testes e exemplos deste repositório usam somente XMLs fictícios. XML de NF-e real contém CNPJ, endereços, valores e pode conter dados pessoais.
- O app não faz callout nem guarda token de terceiros. Os anexos XML ficam na org; revise as permissões e o compartilhamento da sua organização antes de usar dados reais.
- Se um dado sensível vazou: remova do repositório, avise o maintainer por um canal privado e revogue a credencial envolvida fora do Git.
