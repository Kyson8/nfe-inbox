@IsTest
private class NfeReviewTest {
    private static final String KEY_A = '35261212345678000195550010000012341123456785';

    private static String buildXml(
        String key,
        String nfeNumber,
        String item2Value,
        String productsTotal,
        String totalNf
    ) {
        return
            '<?xml version="1.0" encoding="UTF-8"?>' +
            '<nfeProc xmlns="http://www.portalfiscal.inf.br/nfe" versao="4.00">' +
            '<NFe><infNFe Id="NFe' +
            key +
            '" versao="4.00">' +
            '<ide><mod>55</mod><nNF>' +
            nfeNumber +
            '</nNF><serie>1</serie>' +
            '<dhEmi>2026-12-17T10:00:00-03:00</dhEmi></ide>' +
            '<emit><CNPJ>12345678000195</CNPJ><xNome>Fornecedor Exemplo Ltda</xNome></emit>' +
            '<det nItem="1"><prod><cProd>SKU-001</cProd><xProd>Papel A4</xProd>' +
            '<NCM>48025590</NCM><CFOP>5102</CFOP><uCom>UN</uCom><qCom>2.0000</qCom>' +
            '<vUnCom>25.00</vUnCom><vProd>50.00</vProd></prod></det>' +
            '<det nItem="2"><prod><cProd>SKU-002</cProd><xProd>Caneta Azul</xProd>' +
            '<NCM>96081000</NCM><CFOP>5102</CFOP><uCom>UN</uCom><qCom>10.0000</qCom>' +
            '<vUnCom>1.00</vUnCom><vProd>' +
            item2Value +
            '</vProd></prod></det>' +
            '<total><ICMSTot><vProd>' +
            productsTotal +
            '</vProd><vNF>' +
            totalNf +
            '</vNF></ICMSTot></total>' +
            '</infNFe></NFe>' +
            '<protNFe versao="4.00"><infProt><chNFe>' +
            key +
            '</chNFe><cStat>100</cStat></infProt></protNFe>' +
            '</nfeProc>';
    }

    private static String validXml() {
        return buildXml(KEY_A, '1234', '10.00', '60.00', '60.00');
    }

    private static Id importValidInvoice() {
        NfeImportResult imported = NfeInvoiceService.importXml(validXml(), 'review.xml');
        return imported.invoiceId;
    }

    private static PurchaseOrder__c createOrder(Id supplierId) {
        PurchaseOrder__c order = new PurchaseOrder__c(
            Supplier__c = supplierId,
            Status__c = 'Open',
            OrderDate__c = Date.today(),
            TotalAmount__c = 60
        );
        insert order;
        return order;
    }

    private static PurchaseOrderItem__c orderItem(
        Id orderId,
        String code,
        Decimal quantity,
        Decimal unitPrice
    ) {
        return new PurchaseOrderItem__c(
            PurchaseOrder__c = orderId,
            ProductCode__c = code,
            Description__c = code,
            Quantity__c = quantity,
            UnitPrice__c = unitPrice,
            LineTotal__c = quantity * unitPrice
        );
    }

    @IsTest
    static void reviewApprovalHappyPath() {
        Id invoiceId = importValidInvoice();

        NfeReviewResult review = NfeInvoiceReviewService.getReview(invoiceId);
        System.assertEquals('Received', review.status);
        System.assertEquals('Recebida', review.statusLabel);
        System.assertEquals('Gestão', review.approvalLevel);
        System.assertEquals(false, review.needsDirectorApproval);
        System.assertEquals(true, review.canStartReview);
        System.assertEquals(false, review.canApprove);
        System.assertEquals(true, review.canReject);
        System.assertEquals(true, review.canLinkPurchaseOrder);
        System.assertEquals(2, review.items.size());
        System.assertEquals(60.00, review.itemsTotal);
        System.assertEquals(0.00, review.differenceAmount);
        System.assertEquals(0, review.purchaseOrderOptions.size());

        review = NfeInvoiceReviewService.startReview(invoiceId);
        System.assertEquals('UnderReview', review.status);
        System.assertEquals('Em conferência', review.statusLabel);
        System.assertEquals(false, review.canStartReview);
        System.assertEquals(true, review.canApprove);

        review = NfeInvoiceReviewService.approveInvoice(invoiceId);
        System.assertEquals('Approved', review.status);
        System.assertEquals('Aprovada', review.statusLabel);
        System.assertNotEquals(null, review.approvedAt);
        System.assertNotEquals(null, review.approvedByName);
        System.assertEquals(false, review.canApprove);
        System.assertEquals(false, review.canReject);
        System.assertEquals(false, review.canLinkPurchaseOrder);

        Boolean thrown = false;
        try {
            NfeInvoiceReviewService.rejectInvoice(invoiceId, 'tarde demais');
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            thrown = true;
        }
        System.assert(thrown, 'Nota aprovada não deve aceitar rejeição.');
    }

    @IsTest
    static void rejectRequiresReasonAndWorks() {
        Id invoiceId = importValidInvoice();

        Boolean thrown = false;
        try {
            NfeInvoiceReviewService.rejectInvoice(invoiceId, '   ');
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            thrown = true;
        }
        System.assert(thrown, 'Rejeição sem motivo deve falhar.');

        NfeReviewResult review = NfeInvoiceReviewService.rejectInvoice(
            invoiceId,
            'Preço acima do combinado'
        );
        System.assertEquals('Rejected', review.status);
        System.assertEquals('Rejeitada', review.statusLabel);
        System.assertEquals('Preço acima do combinado', review.rejectionReason);
        System.assertEquals(false, review.canApprove);
        System.assertEquals(false, review.canReject);
        System.assertEquals(false, review.canStartReview);
    }

    @IsTest
    static void divergentInvoiceCannotBeApproved() {
        String divergentXml = buildXml(KEY_A, '1234', '12.00', '60.00', '60.00');
        Id invoiceId = NfeInvoiceService.importXml(divergentXml, 'divergente.xml').invoiceId;

        NfeReviewResult review = NfeInvoiceReviewService.getReview(invoiceId);
        System.assertEquals('WithDivergence', review.status);
        System.assertEquals(false, review.canStartReview);
        System.assertEquals(false, review.canApprove);
        System.assertEquals(true, review.canReject);
        System.assertEquals(2.00, review.differenceAmount);
        System.assert(review.approvalMessage.contains('divergência'));

        Boolean thrown = false;
        try {
            NfeInvoiceReviewService.approveInvoice(invoiceId);
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            thrown = true;
        }
        System.assert(thrown, 'Nota divergente não deve ser aprovada.');
    }

    @IsTest
    static void purchaseOrderMatchConforms() {
        Id invoiceId = importValidInvoice();
        Id supplierId = [SELECT Supplier__c FROM NfeInvoice__c WHERE Id = :invoiceId].Supplier__c;
        PurchaseOrder__c order = createOrder(supplierId);
        insert new List<PurchaseOrderItem__c>{
            orderItem(order.Id, 'SKU-001', 2, 25),
            orderItem(order.Id, 'SKU-002', 10, 1)
        };

        NfeReviewResult beforeLink = NfeInvoiceReviewService.getReview(invoiceId);
        System.assertEquals(1, beforeLink.purchaseOrderOptions.size());
        System.assert(beforeLink.purchaseOrderOptions[0].label.contains('R$ 60,00'));

        NfeReviewResult review = NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, order.Id);

        System.assertEquals(order.Id, review.purchaseOrderId);
        System.assert(review.purchaseOrderCheck.contains('Conferência conforme'));
        System.assert(review.purchaseOrderCheck.contains('tolerância de 2%'));
        System.assertEquals(1, review.purchaseOrderOptions.size());
    }

    @IsTest
    static void purchaseOrderMatchFlagsDifferences() {
        Id invoiceId = importValidInvoice();
        Id supplierId = [SELECT Supplier__c FROM NfeInvoice__c WHERE Id = :invoiceId].Supplier__c;
        PurchaseOrder__c order = createOrder(supplierId);
        insert new List<PurchaseOrderItem__c>{
            orderItem(order.Id, 'SKU-001', 1, 30),
            orderItem(order.Id, 'SKU-003', 1, 5)
        };

        NfeReviewResult review = NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, order.Id);

        System.assert(review.purchaseOrderCheck.contains('Quantidade diferente em SKU-001: nota 2 x pedido 1'));
        System.assert(review.purchaseOrderCheck.contains('Preço diferente em SKU-001'));
        System.assert(review.purchaseOrderCheck.contains('nota R$ 25,00 x pedido R$ 30,00'));
        System.assert(review.purchaseOrderCheck.contains('Item fora do pedido: SKU-002'));
        System.assert(review.purchaseOrderCheck.contains('Item do pedido ausente na nota: SKU-003'));
    }

    @IsTest
    static void rejectsOrderFromAnotherSupplier() {
        Id invoiceId = importValidInvoice();
        Account other = new Account(Name = 'Outro Fornecedor', CNPJ__c = '98765432000199');
        insert other;
        PurchaseOrder__c order = createOrder(other.Id);

        Boolean thrown = false;
        try {
            NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, order.Id);
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            thrown = true;
            System.assert(e.getMessage().contains('outro fornecedor'));
        }
        System.assert(thrown, 'Pedido de outro fornecedor deve ser recusado.');
    }

    @IsTest
    static void directorApprovalFlagByAmount() {
        Account supplier = new Account(
            Name = 'Fornecedor Caro',
            CNPJ__c = '98765432000199'
        );
        insert supplier;
        NfeInvoice__c invoice = new NfeInvoice__c(
            AccessKey__c = '35261212345678000195550010000009991111122222',
            Supplier__c = supplier.Id,
            Status__c = 'Received',
            TotalAmount__c = 6000,
            ProductsTotal__c = 0
        );
        insert invoice;

        NfeReviewResult review = NfeInvoiceReviewService.getReview(invoice.Id);
        System.assertEquals(true, review.needsDirectorApproval);
        System.assertEquals('Diretoria', review.approvalLevel);

        review = NfeInvoiceReviewService.startReview(invoice.Id);
        Boolean hasPermission = FeatureManagement.checkPermission('Nfe_Inbox_Diretoria');
        System.assertEquals(hasPermission, review.canApprove);

        if (hasPermission) {
            review = NfeInvoiceReviewService.approveInvoice(invoice.Id);
            System.assertEquals('Approved', review.status);
        } else {
            Boolean thrown = false;
            try {
                NfeInvoiceReviewService.approveInvoice(invoice.Id);
            } catch (NfeInvoiceReviewService.NfeReviewException e) {
                thrown = true;
                System.assert(e.getMessage().contains('diretoria'));
            }
            System.assert(thrown, 'Acima da alçada exige permissão da diretoria.');
        }
    }

    @IsTest
    static void dashboardShowsImportedInvoice() {
        importValidInvoice();

        NfeDashboardData data = NfeDashboardController.getData();
        System.assertEquals(1, data.totalCount);
        System.assertEquals(60.00, data.totalAmount);
        System.assertEquals(1, data.pendingCount);
        System.assertEquals(60.00, data.pendingAmount);
        System.assertEquals(0, data.divergentCount);
        System.assertEquals(0, data.approvedCount);
        System.assertEquals(1, data.topSuppliers.size());
        System.assertEquals(0, data.recentDivergences.size());
    }

    @IsTest
    static void emailHandlerImportsXmlAttachment() {
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        email.subject = 'NF-e para importação';
        Messaging.InboundEmail.BinaryAttachment attachment =
            new Messaging.InboundEmail.BinaryAttachment();
        attachment.fileName = 'email-nfe.xml';
        attachment.body = Blob.valueOf(validXml());
        email.binaryAttachments = new List<Messaging.InboundEmail.BinaryAttachment>{
            attachment
        };

        NfeInboxEmailHandler handler = new NfeInboxEmailHandler();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(
            email,
            new Messaging.InboundEnvelope()
        );

        System.assertEquals(true, result.success);
        System.assert(result.message.contains('1 importada(s)'));
        System.assertEquals(1, [SELECT COUNT() FROM NfeInvoice__c]);

        Messaging.InboundEmailResult duplicate = handler.handleInboundEmail(
            email,
            new Messaging.InboundEnvelope()
        );
        System.assertEquals(true, duplicate.success);
        System.assert(duplicate.message.contains('1 já importada(s)'));
        System.assertEquals(1, [SELECT COUNT() FROM NfeInvoice__c]);
    }

    @IsTest
    static void emailHandlerWithoutXmlFails() {
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        NfeInboxEmailHandler handler = new NfeInboxEmailHandler();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(
            email,
            new Messaging.InboundEnvelope()
        );
        System.assertEquals(false, result.success);
        System.assert(result.message.contains('Nenhum anexo XML'));
    }
}
