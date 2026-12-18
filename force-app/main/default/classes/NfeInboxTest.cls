@IsTest
private class NfeInboxTest {
    private static final String KEY_A = '35261212345678000195550010000012341123456785';
    private static final String KEY_B = '35261212345678000195550010000012351876543216';

    private static String validXml() {
        return NfeXmlTestData.buildXml(KEY_A, '1234', '10.00', '60.00', '60.00', KEY_A);
    }

    private static void assertParserError(String xml, String expectedFragment) {
        Boolean thrown = false;
        try {
            NfeXmlParser.parse(xml);
        } catch (NfeXmlParser.NfeXmlException e) {
            thrown = true;
            System.assert(
                e.getMessage().contains(expectedFragment),
                'Mensagem inesperada: ' + e.getMessage()
            );
        }
        System.assert(thrown, 'Deveria ter lançado NfeXmlException.');
    }

    @IsTest
    static void importsValidInvoiceAndIsIdempotent() {
        NfeImportResult preview = NfeInvoiceService.previewXml(validXml());
        System.assertEquals(false, preview.duplicate);
        System.assertEquals(2, preview.items.size());
        System.assertEquals(60.00, preview.itemsTotal);
        System.assertEquals(0.00, preview.differenceAmount);
        System.assertEquals(0, [SELECT COUNT() FROM NfeInvoice__c]);

        NfeImportResult first = NfeInvoiceService.importXml(validXml(), 'nfe-exemplo.xml');

        System.assertEquals(false, first.duplicate);
        System.assertEquals('Received', first.status);
        System.assertEquals('Recebida', first.statusLabel);
        System.assertEquals(60.00, first.totalAmount);
        System.assertEquals(60.00, first.productsTotal);
        System.assertEquals(2, first.itemCount);
        System.assertEquals('Fornecedor Exemplo Ltda', first.supplierName);
        System.assertNotEquals(null, first.invoiceId);
        System.assertEquals('nfe-exemplo.xml', first.fileName);
        System.assertEquals(KEY_A, first.accessKey);
        System.assertEquals(2, first.items.size());
        System.assertEquals(60.00, first.itemsTotal);
        System.assertEquals(0.00, first.differenceAmount);
        System.assertEquals('Papel A4', first.items[0].description);

        NfeInvoice__c invoice = [
            SELECT
                Id,
                Name,
                AccessKey__c,
                Number__c,
                Series__c,
                IssueDate__c,
                TotalAmount__c,
                ProductsTotal__c,
                Status__c,
                Supplier__c,
                SupplierCNPJ__c,
                Supplier__r.Name,
                Supplier__r.CNPJ__c,
                XmlFileName__c,
                DivergenceReason__c
            FROM NfeInvoice__c
            WHERE Id = :first.invoiceId
        ];
        System.assertEquals(KEY_A, invoice.AccessKey__c);
        System.assertEquals('1234', invoice.Number__c);
        System.assertEquals('1', invoice.Series__c);
        System.assertEquals(Date.newInstance(2026, 12, 17), invoice.IssueDate__c);
        System.assertEquals('Fornecedor Exemplo Ltda', invoice.Supplier__r.Name);
        System.assertEquals('12345678000195', invoice.Supplier__r.CNPJ__c);
        System.assertEquals('nfe-exemplo.xml', invoice.XmlFileName__c);
        System.assertEquals(null, invoice.DivergenceReason__c);

        List<NfeInvoiceItem__c> lines = [
            SELECT
                ProductCode__c,
                Description__c,
                Ncm__c,
                Cfop__c,
                Unit__c,
                Quantity__c,
                UnitPrice__c,
                LineTotal__c
            FROM NfeInvoiceItem__c
            WHERE Invoice__c = :first.invoiceId
            ORDER BY ProductCode__c
        ];
        System.assertEquals(2, lines.size());
        System.assertEquals('SKU-001', lines[0].ProductCode__c);
        System.assertEquals('Papel A4', lines[0].Description__c);
        System.assertEquals('48025590', lines[0].Ncm__c);
        System.assertEquals('5102', lines[0].Cfop__c);
        System.assertEquals('UN', lines[0].Unit__c);
        System.assertEquals(2.0000, lines[0].Quantity__c);
        System.assertEquals(25.00, lines[0].UnitPrice__c);
        System.assertEquals(50.00, lines[0].LineTotal__c);
        System.assertEquals('SKU-002', lines[1].ProductCode__c);
        System.assertEquals(10.00, lines[1].LineTotal__c);
        System.assertEquals(1, [SELECT COUNT() FROM Account]);

        List<ContentVersion> versions = [
            SELECT Id, Title, ContentDocumentId
            FROM ContentVersion
            WHERE Title = 'nfe-exemplo.xml'
        ];
        System.assertEquals(1, versions.size());
        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM ContentDocumentLink
                WHERE
                    LinkedEntityId = :first.invoiceId
                    AND ContentDocumentId = :versions[0].ContentDocumentId
            ]
        );

        NfeImportResult duplicate = NfeInvoiceService.importXml(validXml(), 'outra-vez.xml');
        System.assertEquals(true, duplicate.duplicate);
        System.assertEquals(first.invoiceId, duplicate.invoiceId);
        System.assertEquals(2, duplicate.itemCount);
        System.assert(duplicate.message.contains('já foi importada'));
        System.assert(duplicate.message.contains(first.invoiceName));
        System.assertEquals('outra-vez.xml', duplicate.fileName);
        System.assertEquals(KEY_A, duplicate.accessKey);
        System.assertEquals(1, [SELECT COUNT() FROM NfeInvoice__c]);
        System.assertEquals(2, [SELECT COUNT() FROM NfeInvoiceItem__c]);
        System.assertEquals(1, [SELECT COUNT() FROM Account]);
        System.assertEquals(1, [SELECT COUNT() FROM ContentVersion WHERE Title = 'nfe-exemplo.xml']);

        NfeImportResult previewAgain = NfeInvoiceService.previewXml(validXml());
        System.assertEquals(true, previewAgain.duplicate);
        System.assertEquals(first.invoiceId, previewAgain.invoiceId);
        System.assertEquals(first.invoiceName, previewAgain.invoiceName);
    }

    @IsTest
    static void flagsItemTotalDivergence() {
        String divergentXml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '12.00', '60.00', '60.00', KEY_A
        );
        NfeImportResult result = NfeInvoiceService.importXml(divergentXml, 'divergente.xml');

        System.assertEquals('WithDivergence', result.status);
        System.assertEquals('Com divergência', result.statusLabel);
        System.assert(result.divergenceReason.contains('difere'));
        System.assert(result.message.contains('divergência'));
        System.assertEquals(62.00, result.itemsTotal);
        System.assertEquals(2.00, result.differenceAmount);

        NfeInvoice__c invoice = [
            SELECT Status__c, DivergenceReason__c
            FROM NfeInvoice__c
            WHERE Id = :result.invoiceId
        ];
        System.assertEquals('WithDivergence', invoice.Status__c);
        System.assert(invoice.DivergenceReason__c.contains('62.00'));
    }

    @IsTest
    static void reusesSupplierByCnpj() {
        Account existingSupplier = new Account(
            Name = 'Fornecedor Já Cadastrado',
            CNPJ__c = '12345678000195'
        );
        insert existingSupplier;

        NfeImportResult result = NfeInvoiceService.importXml(validXml(), 'existente.xml');

        NfeInvoice__c invoice = [SELECT Supplier__c FROM NfeInvoice__c WHERE Id = :result.invoiceId];
        System.assertEquals(existingSupplier.Id, invoice.Supplier__c);
        System.assertEquals(1, [SELECT COUNT() FROM Account]);
    }

    @IsTest
    static void controllerImportsSecondValidInvoice() {
        String xml = NfeXmlTestData.buildXml(KEY_B, '1235', '10.00', '60.00', '60.00', KEY_B);
        NfeImportResult result = NfeInvoiceController.importXml(xml, 'controlador.xml');
        System.assertEquals('Received', result.status);
        System.assertEquals(2, result.itemCount);
    }

    @IsTest
    static void rejectsInvalidCheckDigit() {
        String badKey = KEY_A.substring(0, 43) + '9';
        String xml = NfeXmlTestData.buildXml(
            badKey, '1234', '10.00', '60.00', '60.00', badKey
        );
        assertParserError(xml, 'Dígito verificador');
    }

    @IsTest
    static void rejectsOtherModel() {
        String xml = validXml().replace('<mod>55</mod>', '<mod>65</mod>');
        assertParserError(xml, 'modelo 55');
    }

    @IsTest
    static void rejectsUnauthorizedProtocol() {
        String xml = validXml().replace('<cStat>100</cStat>', '<cStat>101</cStat>');
        assertParserError(xml, 'não autorizada');
    }

    @IsTest
    static void rejectsMissingOrWrongRecipient() {
        String destination = '<dest><CNPJ>' + NfeXmlTestData.companyCnpj() + '</CNPJ></dest>';
        assertParserError(validXml().replace(destination, ''), 'destinatário');
        String wrongCnpj = NfeXmlTestData.companyCnpj() == '99999999000199'
            ? '00000000000000'
            : '99999999000199';
        assertParserError(
            validXml().replace(destination, '<dest><CNPJ>' + wrongCnpj + '</CNPJ></dest>'),
            'outro destinatário'
        );
    }

    @IsTest
    static void rejectsProtocolKeyMismatch() {
        String xml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '10.00', '60.00', '60.00', KEY_B
        );
        assertParserError(xml, 'protocolo');
    }

    @IsTest
    static void rejectsMissingSupplierAndInvalidXml() {
        String noCnpj = validXml().replace('<CNPJ>12345678000195</CNPJ>', '<CNPJ></CNPJ>');
        assertParserError(noCnpj, 'CNPJ');
        assertParserError('', 'vazio');
        assertParserError('<foo/>', 'não é uma NF-e');
        assertParserError('<nfeProc>', 'XML inválido');
    }

    @IsTest
    static void rejectsMissingGroupsAndInvalidKey() {
        assertParserError(
            '<nfeProc xmlns="http://www.portalfiscal.inf.br/nfe"></nfeProc>',
            'elemento NFe'
        );
        assertParserError(
            '<NFe xmlns="http://www.portalfiscal.inf.br/nfe"></NFe>',
            'grupo infNFe'
        );
        assertParserError(
            NfeXmlTestData.buildXml('123', '1234', '10.00', '60.00', '60.00', null),
            'Chave de acesso'
        );

        String noIde = validXml().replace(
            '<ide><mod>55</mod><nNF>1234</nNF><serie>1</serie>' +
            '<dhEmi>2026-12-17T10:00:00-03:00</dhEmi></ide>',
            ''
        );
        assertParserError(noIde, 'grupo ide');

        String noEmit = validXml().replace(
            '<emit><CNPJ>12345678000195</CNPJ>' +
            '<xNome>Fornecedor Exemplo Ltda</xNome></emit>',
            ''
        );
        assertParserError(noEmit, 'emitente');
    }

    @IsTest
    static void rejectsBlankOrMalformedFields() {
        assertParserError(
            validXml().replace(
                '<xNome>Fornecedor Exemplo Ltda</xNome>',
                '<xNome></xNome>'
            ),
            'razão social'
        );
        assertParserError(
            validXml().replace('<CNPJ>12345678000195</CNPJ>', ''),
            'CNPJ'
        );
        assertParserError(
            validXml().replace('<xProd>Papel A4</xProd>', '<xProd></xProd>'),
            'sem descrição'
        );
        assertParserError(
            validXml().replace(
                '<dhEmi>2026-12-17T10:00:00-03:00</dhEmi>',
                '<dhEmi>data inválida</dhEmi>'
            ),
            'Data de emissão inválida'
        );
        assertParserError(
            validXml().replace('<vNF>60.00</vNF>', '<vNF></vNF>'),
            'valor total (vNF)'
        );
        assertParserError(
            validXml().replace('<vNF>60.00</vNF>', '<vNF>abc</vNF>'),
            'Valor numérico inválido'
        );

        NfeXmlParser.ParsedInvoice withoutDate = NfeXmlParser.parse(
            validXml().replace(
                '<dhEmi>2026-12-17T10:00:00-03:00</dhEmi>',
                '<dhEmi></dhEmi>'
            )
        );
        System.assertEquals(null, withoutDate.issueDate);
    }

    @IsTest
    static void skipsDetWithoutProdAndRejectsEmptyItems() {
        String withEmptyDet = validXml().replace(
            '</infNFe>',
            '<det nItem="3"></det></infNFe>'
        );
        System.assertEquals(2, NfeXmlParser.parse(withEmptyDet).items.size());

        String xml = validXml();
        String withoutItems =
            xml.substring(0, xml.indexOf('<det nItem="1">')) +
            xml.substring(xml.indexOf('<total>'));
        assertParserError(withoutItems, 'não tem itens');
    }

    @IsTest
    static void acceptsKeyWithZeroCheckDigit() {
        String zeroDvKey = '35261212345678000195550010000012341123400020';
        String xml = NfeXmlTestData.buildXml(
            zeroDvKey, '1234', '10.00', '60.00', '60.00', zeroDvKey
        );
        System.assertEquals(zeroDvKey, NfeXmlParser.parse(xml).accessKey);
    }

    @IsTest
    static void acceptsBareNfeRoot() {
        String xml = validXml();
        Integer startIdx = xml.indexOf('<NFe>');
        Integer endIdx = xml.lastIndexOf('</NFe>') + 7;
        String bare = '<?xml version="1.0" encoding="UTF-8"?>' + xml.substring(startIdx, endIdx);

        NfeXmlParser.ParsedInvoice parsed = NfeXmlParser.parse(bare);
        System.assertEquals(KEY_A, parsed.accessKey);
        System.assertEquals(2, parsed.items.size());
        System.assertEquals('Fornecedor Exemplo Ltda', parsed.supplierName);
    }

    @IsTest
    static void controllerSurfacesError() {
        NfeImportResult preview = NfeInvoiceController.previewXml(validXml());
        System.assertEquals(2, preview.itemCount);
        System.assertEquals(false, preview.duplicate);

        Boolean thrown = false;
        try {
            NfeInvoiceController.importXml('<foo/>', 'invalido.xml');
        } catch (AuraHandledException e) {
            thrown = true;
        }
        System.assert(thrown, 'Controller deveria falhar para XML que não é NF-e.');

        thrown = false;
        try {
            NfeInvoiceController.previewXml('<foo/>');
        } catch (AuraHandledException e) {
            thrown = true;
        }
        System.assert(thrown, 'Preview deveria falhar para XML que não é NF-e.');
    }
}
