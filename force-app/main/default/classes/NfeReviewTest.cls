@IsTest
private class NfeReviewTest {
    private static final String KEY_A = '35261212345678000195550010000012341123456785';
    private static final String KEY_B = '35261212345678000195550010000012351876543216';

    private static String validXml() {
        return NfeXmlTestData.buildXml(KEY_A, '1234', '10.00', '60.00', '60.00', KEY_A);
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
        System.assertEquals(false, review.canReject);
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
        System.assertEquals(true, review.canReject);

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

        thrown = false;
        try {
            NfeInvoiceReviewService.startReview(invoiceId);
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            thrown = true;
        }
        System.assert(thrown, 'Nota aprovada não deve iniciar conferência.');

        thrown = false;
        try {
            NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, UserInfo.getUserId());
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            thrown = true;
        }
        System.assert(thrown, 'Nota aprovada não deve trocar de pedido.');
    }

    @IsTest
    static void rejectRequiresReasonAndWorks() {
        Id invoiceId = importValidInvoice();

        Boolean early = false;
        try {
            NfeInvoiceReviewService.rejectInvoice(invoiceId, 'Rejeitar sem iniciar');
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            early = true;
        }
        System.assert(early, 'Rejeitar antes de iniciar a conferência deve falhar.');
        NfeInvoiceReviewService.startReview(invoiceId);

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
        String divergentXml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '12.00', '60.00', '60.00', KEY_A
        );
        Id invoiceId = NfeInvoiceService.importXml(divergentXml, 'divergente.xml').invoiceId;

        NfeReviewResult review = NfeInvoiceReviewService.getReview(invoiceId);
        System.assertEquals('WithDivergence', review.status);
        System.assertEquals(true, review.canStartReview);
        System.assertEquals(false, review.canApprove);
        System.assertEquals(false, review.canReject);
        System.assertEquals(2.00, review.differenceAmount);
        System.assert(review.approvalMessage.contains('divergência'));

        Boolean thrown = false;
        try {
            NfeInvoiceReviewService.approveInvoice(invoiceId);
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            thrown = true;
        }
        System.assert(thrown, 'Nota divergente não deve ser aprovada.');

        review = NfeInvoiceReviewService.startReview(invoiceId);
        System.assertEquals('UnderReview', review.status);
        System.assertEquals(false, review.canApprove);
        System.assertEquals(true, review.canReject);

        Boolean approveBlocked = false;
        try {
            NfeInvoiceReviewService.approveInvoice(invoiceId);
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            approveBlocked = true;
            System.assert(e.getMessage().contains('divergência'));
        }
        System.assert(approveBlocked, 'Nota divergente não deve ser aprovada.');

        review = NfeInvoiceReviewService.rejectInvoice(
            invoiceId,
            'Divergência de valores'
        );
        System.assertEquals('Rejected', review.status);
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

        Boolean missingOrderThrown = false;
        try {
            NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, UserInfo.getUserId());
        } catch (NfeInvoiceReviewService.NfeReviewException e) {
            missingOrderThrown = true;
            System.assert(e.getMessage().contains('não encontrado'));
        }
        System.assert(missingOrderThrown, 'Pedido inexistente deve falhar.');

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
    static void purchaseOrderZeroPriceMustMatchZeroInvoicePrice() {
        Id invoiceId = importValidInvoice();
        Id supplierId = [SELECT Supplier__c FROM NfeInvoice__c WHERE Id = :invoiceId].Supplier__c;
        PurchaseOrder__c order = createOrder(supplierId);
        insert new List<PurchaseOrderItem__c>{
            orderItem(order.Id, 'SKU-001', 2, 0),
            orderItem(order.Id, 'SKU-002', 10, 1)
        };

        NfeReviewResult review = NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, order.Id);
        System.assert(review.purchaseOrderCheck.contains('Preço diferente em SKU-001'));
        System.assert(review.purchaseOrderCheck.contains('nota R$ 25,00 x pedido R$ 0,00'));
    }

    @IsTest
    static void purchaseOrderRepeatedCodeWithDifferentPricesIsFlagged() {
        Id invoiceId = importValidInvoice();
        Id supplierId = [SELECT Supplier__c FROM NfeInvoice__c WHERE Id = :invoiceId].Supplier__c;
        PurchaseOrder__c order = createOrder(supplierId);
        insert new List<PurchaseOrderItem__c>{
            orderItem(order.Id, 'SKU-001', 1, 25),
            orderItem(order.Id, 'SKU-001', 1, 30),
            orderItem(order.Id, 'SKU-002', 10, 1)
        };

        NfeReviewResult review = NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, order.Id);
        System.assert(
            review.purchaseOrderCheck.contains('Preços diferentes para o mesmo código: SKU-001')
        );
        System.assert(!review.purchaseOrderCheck.contains('Conferência conforme'));
    }

    @IsTest
    static void purchaseOrderSearchFindsOrdersBeyondFirstPage() {
        Id invoiceId = importValidInvoice();
        Id supplierId = [SELECT Supplier__c FROM NfeInvoice__c WHERE Id = :invoiceId].Supplier__c;
        List<PurchaseOrder__c> orders = new List<PurchaseOrder__c>();
        for (Integer i = 0; i < 201; i++) {
            orders.add(
                new PurchaseOrder__c(
                    Supplier__c = supplierId,
                    Status__c = 'Open',
                    OrderDate__c = Date.today(),
                    TotalAmount__c = 10
                )
            );
        }
        insert orders;

        NfeReviewResult review = NfeInvoiceReviewService.getReview(invoiceId);
        System.assertEquals(200, review.purchaseOrderOptions.size());
        System.assertEquals(true, review.purchaseOrderOptionsTruncated);
        NfeOrderSearchResult search = NfeInvoiceReviewService.searchPurchaseOrders(
            invoiceId,
            'PC-'
        );
        System.assertEquals(50, search.options.size());
        System.assertEquals(true, search.truncated);
        NfeOrderSearchResult noResults = NfeInvoiceReviewService.searchPurchaseOrders(
            invoiceId,
            'ZZZ'
        );
        System.assertEquals(0, noResults.options.size());
        System.assertEquals(false, noResults.truncated);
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
            ProductsTotal__c = 0,
            XmlFileName__c = 'teste.xml'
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
    static void startedDivergentInvoiceStaysInDivergentCount() {
        String divergentXml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '12.00', '60.00', '60.00', KEY_A
        );
        Id invoiceId = NfeInvoiceService.importXml(divergentXml, 'divergente.xml').invoiceId;
        NfeInvoiceReviewService.startReview(invoiceId);

        NfeDashboardData data = NfeDashboardController.getData();
        System.assertEquals(1, data.divergentCount);
        System.assertEquals(0, data.pendingCount);
        System.assertEquals(0, data.pendingAmount);
        System.assertEquals(1, data.recentDivergences.size());

        NfeInvoiceReviewService.rejectInvoice(invoiceId, 'Divergência de valores');
        data = NfeDashboardController.getData();
        System.assertEquals(1, data.rejectedCount);
        System.assertEquals(0, data.divergentCount);
        System.assertEquals(0, data.pendingCount);
    }

    @IsTest
    static void dashboardCountsApprovalsAndSupplierTotals() {
        NfeImportResult first = NfeInvoiceService.importXml(validXml(), 'a.xml');
        String secondXml = NfeXmlTestData.buildXml(
            KEY_B, '1235', '10.00', '60.00', '60.00', KEY_B
        );
        NfeInvoiceService.importXml(secondXml, 'b.xml');
        NfeInvoiceReviewService.startReview(first.invoiceId);
        NfeInvoiceReviewService.approveInvoice(first.invoiceId);

        NfeDashboardData data = NfeDashboardController.getData();
        System.assertEquals(2, data.totalCount);
        System.assertEquals(1, data.approvedCount);
        System.assertEquals(1, data.pendingCount);
        System.assertEquals(120.00, data.totalAmount);
        System.assertEquals(60.00, data.pendingAmount);
        System.assert(data.averageApprovalHours >= 0);
        System.assertEquals(1, data.topSuppliers.size());
        System.assert(data.topSuppliers[0].contains('2 nota(s)'));
        System.assert(data.topSuppliers[0].contains('R$ 120,00'));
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

    @IsTest
    static void emailHandlerRejectsNonXmlAttachments() {
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        Messaging.InboundEmail.BinaryAttachment attachment =
            new Messaging.InboundEmail.BinaryAttachment();
        attachment.fileName = 'nota.pdf';
        attachment.body = Blob.valueOf('não é XML');
        email.binaryAttachments = new List<Messaging.InboundEmail.BinaryAttachment>{
            attachment
        };

        NfeInboxEmailHandler handler = new NfeInboxEmailHandler();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(
            email,
            new Messaging.InboundEnvelope()
        );
        System.assertEquals(false, result.success);
        System.assert(result.message.contains('Nenhum anexo XML'));
        System.assertEquals(0, [SELECT COUNT() FROM NfeInvoice__c]);
    }

    @IsTest
    static void emailHandlerReportsInvalidXmlAttachment() {
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        Messaging.InboundEmail.BinaryAttachment attachment =
            new Messaging.InboundEmail.BinaryAttachment();
        attachment.fileName = 'invalido.xml';
        attachment.body = Blob.valueOf('<foo/>');
        email.binaryAttachments = new List<Messaging.InboundEmail.BinaryAttachment>{
            attachment
        };

        NfeInboxEmailHandler handler = new NfeInboxEmailHandler();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(
            email,
            new Messaging.InboundEnvelope()
        );
        System.assertEquals(false, result.success);
        System.assert(result.message.contains('1 erro(s)'));
        System.assert(result.message.contains('invalido.xml'));
        System.assertEquals(0, [SELECT COUNT() FROM NfeInvoice__c]);
    }

    @IsTest
    static void emailHandlerRollsBackPartialImport() {
        String longDescription = '';
        for (Integer i = 0; i < 300; i++) {
            longDescription += 'A';
        }
        String invalidItemXml = validXml().replace(
            '<xProd>Papel A4</xProd>',
            '<xProd>' + longDescription + '</xProd>'
        );
        Messaging.InboundEmail email = new Messaging.InboundEmail();
        Messaging.InboundEmail.BinaryAttachment attachment =
            new Messaging.InboundEmail.BinaryAttachment();
        attachment.fileName = 'falha-parcial.xml';
        attachment.body = Blob.valueOf(invalidItemXml);
        email.binaryAttachments = new List<Messaging.InboundEmail.BinaryAttachment>{
            attachment
        };

        NfeInboxEmailHandler handler = new NfeInboxEmailHandler();
        Messaging.InboundEmailResult result = handler.handleInboundEmail(
            email,
            new Messaging.InboundEnvelope()
        );
        System.assertEquals(false, result.success);
        System.assert(result.message.contains('1 erro(s)'));
        System.assertEquals(0, [SELECT COUNT() FROM NfeInvoice__c]);
        System.assertEquals(0, [SELECT COUNT() FROM NfeInvoiceItem__c]);
        System.assertEquals(0, [SELECT COUNT() FROM Account]);
    }

    @IsTest
    static void directEditCannotSkipReview() {
        Id invoiceId = importValidInvoice();
        NfeInvoice__c invoice = [SELECT Id, Status__c FROM NfeInvoice__c WHERE Id = :invoiceId];
        invoice.Status__c = 'Approved';

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
            System.assert(e.getDmlMessage(0).contains('Em conferência'));
        }
        System.assert(thrown, 'Mudança direta para Aprovada deve ser bloqueada.');
        System.assertEquals(
            'Received',
            [SELECT Status__c FROM NfeInvoice__c WHERE Id = :invoiceId].Status__c
        );
    }

    @IsTest
    static void newInvoiceCannotStartApproved() {
        Account supplier = new Account(
            Name = 'Fornecedor Teste',
            CNPJ__c = '98765432000199'
        );
        insert supplier;
        NfeInvoice__c invoice = new NfeInvoice__c(
            AccessKey__c = '35261212345678000195550010000009991111122222',
            Supplier__c = supplier.Id,
            Status__c = 'Approved',
            TotalAmount__c = 60,
            XmlFileName__c = 'teste.xml'
        );

        Boolean thrown = false;
        try {
            insert invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Insert direto com status Aprovada deve ser bloqueado.');
    }

    @IsTest
    static void manualInvoiceWithoutXmlIsBlocked() {
        Account supplier = new Account(
            Name = 'Fornecedor Teste',
            CNPJ__c = '98765432000199'
        );
        insert supplier;
        NfeInvoice__c invoice = new NfeInvoice__c(
            AccessKey__c = '99991231234567800019555001000000000000000001',
            Supplier__c = supplier.Id,
            Status__c = 'Received'
        );

        Boolean thrown = false;
        try {
            insert invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Nota criada sem XML deve ser bloqueada.');
        System.assertEquals(0, [SELECT COUNT() FROM NfeInvoice__c]);
    }

    @IsTest
    static void finalInvoiceItemsAreLocked() {
        Id invoiceId = importValidInvoice();
        NfeInvoiceReviewService.startReview(invoiceId);
        NfeInvoiceReviewService.approveInvoice(invoiceId);
        NfeInvoiceItem__c item = [
            SELECT Id, Description__c
            FROM NfeInvoiceItem__c
            WHERE Invoice__c = :invoiceId
            LIMIT 1
        ];
        item.Description__c = 'Alterado depois de aprovado';

        Boolean updateBlocked = false;
        try {
            update item;
        } catch (DmlException e) {
            updateBlocked = true;
        }
        System.assert(updateBlocked, 'Item de nota aprovada não deve ser alterado.');

        NfeInvoiceItem__c extra = new NfeInvoiceItem__c(
            Invoice__c = invoiceId,
            Description__c = 'Item inserido depois',
            Quantity__c = 1,
            UnitPrice__c = 1,
            LineTotal__c = 1
        );
        Boolean insertBlocked = false;
        try {
            insert extra;
        } catch (DmlException e) {
            insertBlocked = true;
        }
        System.assert(insertBlocked, 'Item novo em nota aprovada não deve ser aceito.');
    }

    @IsTest
    static void importedValuesCannotChangeBeforeApproval() {
        Id invoiceId = importValidInvoice();
        NfeInvoiceItem__c item = [
            SELECT Id, Description__c
            FROM NfeInvoiceItem__c
            WHERE Invoice__c = :invoiceId
            LIMIT 1
        ];
        item.Description__c = 'Alterado antes da aprovação';

        Boolean itemBlocked = false;
        try {
            update item;
        } catch (DmlException e) {
            itemBlocked = true;
        }
        System.assert(itemBlocked, 'Item importado não deve ser editável.');

        NfeInvoice__c invoice = [
            SELECT Id, ProductsTotal__c
            FROM NfeInvoice__c
            WHERE Id = :invoiceId
        ];
        invoice.ProductsTotal__c = 1;
        Boolean totalBlocked = false;
        try {
            update invoice;
        } catch (DmlException e) {
            totalBlocked = true;
        }
        System.assert(totalBlocked, 'Total dos produtos não deve ser editável.');
    }

    @IsTest
    static void directEditCannotApproveWithDivergence() {
        String divergentXml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '12.00', '60.00', '60.00', KEY_A
        );
        Id invoiceId = NfeInvoiceService.importXml(divergentXml, 'divergente.xml').invoiceId;
        NfeInvoiceReviewService.startReview(invoiceId);
        NfeInvoice__c invoice = [SELECT Id, Status__c FROM NfeInvoice__c WHERE Id = :invoiceId];
        invoice.Status__c = 'Approved';

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Aprovar NF-e divergente deve ser bloqueado.');
        System.assertEquals(
            'UnderReview',
            [SELECT Status__c FROM NfeInvoice__c WHERE Id = :invoiceId].Status__c
        );
    }

    @IsTest
    static void directEditCannotClearDivergence() {
        String divergentXml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '12.00', '60.00', '60.00', KEY_A
        );
        Id invoiceId = NfeInvoiceService.importXml(divergentXml, 'divergente.xml').invoiceId;
        NfeInvoice__c invoice = [
            SELECT Id, DivergenceReason__c
            FROM NfeInvoice__c
            WHERE Id = :invoiceId
        ];
        invoice.DivergenceReason__c = null;

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Apagar o motivo da divergência deve ser bloqueado.');
        System.assert(
            String.isNotBlank(
                [SELECT DivergenceReason__c FROM NfeInvoice__c WHERE Id = :invoiceId]
                .DivergenceReason__c
            )
        );
    }

    @IsTest
    static void directEditCannotChangeTotalAmount() {
        Id invoiceId = importValidInvoice();
        NfeInvoice__c invoice = [
            SELECT Id, Status__c, TotalAmount__c
            FROM NfeInvoice__c
            WHERE Id = :invoiceId
        ];
        invoice.TotalAmount__c = 6000;

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Alterar o total da NF-e deve ser bloqueado.');
        System.assertEquals(
            60.00,
            [SELECT TotalAmount__c FROM NfeInvoice__c WHERE Id = :invoiceId].TotalAmount__c
        );
    }

    @IsTest
    static void directEditCannotReopenDecidedInvoice() {
        Id invoiceId = importValidInvoice();
        NfeInvoiceReviewService.startReview(invoiceId);
        NfeInvoiceReviewService.approveInvoice(invoiceId);
        NfeInvoice__c invoice = [SELECT Id, Status__c FROM NfeInvoice__c WHERE Id = :invoiceId];
        invoice.Status__c = 'Received';

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Reabrir uma NF-e aprovada deve ser bloqueado.');
        System.assertEquals(
            'Approved',
            [SELECT Status__c FROM NfeInvoice__c WHERE Id = :invoiceId].Status__c
        );
    }

    @IsTest
    static void decidedInvoiceCannotChangeAuditOrPurchaseOrder() {
        Id invoiceId = importValidInvoice();
        NfeInvoiceReviewService.startReview(invoiceId);
        NfeInvoiceReviewService.approveInvoice(invoiceId);
        NfeInvoice__c invoice = [
            SELECT Id, Status__c, ApprovedBy__c, Supplier__c, PurchaseOrder__c
            FROM NfeInvoice__c
            WHERE Id = :invoiceId
        ];
        PurchaseOrder__c order = createOrder(invoice.Supplier__c);
        invoice.PurchaseOrder__c = order.Id;
        invoice.ApprovedBy__c = null;

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Uma NF-e decidida não deve aceitar nenhuma edição.');

        NfeInvoice__c reloaded = [
            SELECT Id, Status__c, ApprovedBy__c, PurchaseOrder__c
            FROM NfeInvoice__c
            WHERE Id = :invoiceId
        ];
        System.assertEquals('Approved', reloaded.Status__c);
        System.assertNotEquals(null, reloaded.ApprovedBy__c);
        System.assertEquals(null, reloaded.PurchaseOrder__c);
    }

    @IsTest
    static void openDivergenceFlagCannotBeClearedBeforeReject() {
        String divergentXml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '12.00', '60.00', '60.00', KEY_A
        );
        Id invoiceId = NfeInvoiceService.importXml(divergentXml, 'divergente.xml').invoiceId;
        NfeInvoiceReviewService.startReview(invoiceId);
        NfeInvoice__c invoice = [
            SELECT Id, HasOpenDivergence__c
            FROM NfeInvoice__c
            WHERE Id = :invoiceId
        ];
        invoice.HasOpenDivergence__c = false;

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Desmarcar divergência em aberto exige rejeição.');
        System.assertEquals(
            true,
            [SELECT HasOpenDivergence__c FROM NfeInvoice__c WHERE Id = :invoiceId]
            .HasOpenDivergence__c
        );
    }

    @IsTest
    static void directEditCannotRejectWithoutReason() {
        Id invoiceId = importValidInvoice();
        NfeInvoiceReviewService.startReview(invoiceId);
        NfeInvoice__c invoice = [SELECT Id, Status__c FROM NfeInvoice__c WHERE Id = :invoiceId];
        invoice.Status__c = 'Rejected';

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Rejeitar sem motivo deve ser bloqueado.');
        System.assertEquals(
            'UnderReview',
            [SELECT Status__c FROM NfeInvoice__c WHERE Id = :invoiceId].Status__c
        );
    }

    @IsTest
    static void directEditCannotRejectBeforeReview() {
        Id invoiceId = importValidInvoice();
        NfeInvoice__c invoice = [SELECT Id, Status__c FROM NfeInvoice__c WHERE Id = :invoiceId];
        invoice.Status__c = 'Rejected';
        invoice.RejectionReason__c = 'Motivo informado';

        Boolean thrown = false;
        try {
            update invoice;
        } catch (DmlException e) {
            thrown = true;
        }
        System.assert(thrown, 'Editar direto para Rejeitada antes da conferência deve falhar.');
        System.assertEquals(
            'Received',
            [SELECT Status__c FROM NfeInvoice__c WHERE Id = :invoiceId].Status__c
        );
    }

    @IsTest
    static void keepsUnitPricePrecision() {
        String xml = NfeXmlTestData.buildXml(
            KEY_A, '1234', '10.00', '11.00', '11.00', KEY_A
        );
        xml = xml.replace('<qCom>2.0000</qCom>', '<qCom>3.0000</qCom>');
        xml = xml.replace('<vUnCom>25.00</vUnCom>', '<vUnCom>0.3333333333</vUnCom>');
        xml = xml.replace('<vProd>50.00</vProd>', '<vProd>1.00</vProd>');

        NfeImportResult result = NfeInvoiceService.importXml(xml, 'precisao.xml');
        NfeInvoiceItem__c line = [
            SELECT UnitPrice__c, Quantity__c, LineTotal__c
            FROM NfeInvoiceItem__c
            WHERE Invoice__c = :result.invoiceId AND ProductCode__c = 'SKU-001'
        ];

        System.assertEquals(3.0000, line.Quantity__c);
        System.assertEquals(0.3333333333, line.UnitPrice__c);
        System.assertEquals(1.00, line.LineTotal__c);
    }

    @IsTest
    static void duplicatePreviewUsesStoredValues() {
        NfeImportResult original = NfeInvoiceService.importXml(validXml(), 'original.xml');
        String changed = NfeXmlTestData.buildXml(
            KEY_A, '9999', '20.00', '70.00', '70.00', KEY_A
        );

        NfeImportResult preview = NfeInvoiceService.previewXml(changed);
        System.assertEquals(true, preview.duplicate);
        System.assertEquals('1234', preview.invoiceNumber);
        System.assertEquals(60.00, preview.totalAmount);
        System.assertEquals(60.00, preview.itemsTotal);
        System.assertEquals(10.00, preview.items[1].lineTotal);
        System.assertEquals(original.invoiceName, preview.invoiceName);

        NfeImportResult duplicate = NfeInvoiceService.importXml(changed, 'alterado.xml');
        System.assertEquals(true, duplicate.duplicate);
        System.assertEquals('1234', duplicate.invoiceNumber);
        System.assertEquals(60.00, duplicate.totalAmount);
        System.assertEquals(60.00, duplicate.productsTotal);
        System.assertEquals(10.00, duplicate.items[1].lineTotal);
        System.assertEquals('alterado.xml', duplicate.fileName);
        System.assertEquals(1, [SELECT COUNT() FROM NfeInvoice__c]);
        System.assertEquals(2, [SELECT COUNT() FROM NfeInvoiceItem__c]);
    }

    @IsTest
    static void standardUserWithPermissionSetCanImportAndReview() {
        List<Profile> profiles = [
            SELECT Id
            FROM Profile
            WHERE Name IN ('Standard User', 'Usuário Padrão')
            LIMIT 1
        ];
        if (profiles.isEmpty()) {
            return;
        }

        User testUser = new User(
            FirstName = 'Teste',
            LastName = 'NF-e',
            Alias = 'nfeuser',
            Email = 'nfe.tester@example.com',
            Username = 'nfe.tester.' + DateTime.now().getTime() + '@example.com',
            TimeZoneSidKey = 'America/Sao_Paulo',
            LocaleSidKey = 'pt_BR',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'pt_BR',
            ProfileId = profiles[0].Id
        );
        insert testUser;
        PermissionSet userPermissionSet = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'Nfe_Inbox_User'
            LIMIT 1
        ];
        insert new PermissionSetAssignment(
            AssigneeId = testUser.Id,
            PermissionSetId = userPermissionSet.Id
        );

        System.runAs(testUser) {
            System.assertEquals(false, Schema.sObjectType.NfeInvoice__c.isCreateable());
            NfeImportResult imported = NfeInvoiceService.importXml(validXml(), 'standard.xml');
            System.assertEquals(false, imported.duplicate);
            System.assertNotEquals(null, imported.invoiceId);

            NfeReviewResult review = NfeInvoiceReviewService.getReview(imported.invoiceId);
            System.assertEquals('Received', review.status);
            review = NfeInvoiceReviewService.startReview(imported.invoiceId);

            String highValueXml = NfeXmlTestData.buildXml(
                KEY_B, '6000', '5950.00', '6000.00', '6000.00', KEY_B
            );
            NfeImportResult highValue = NfeInvoiceService.importXml(
                highValueXml,
                'standard-caro.xml'
            );
            NfeInvoiceReviewService.startReview(highValue.invoiceId);
            NfeInvoice__c invoice = [
                SELECT Id, Status__c, TotalAmount__c
                FROM NfeInvoice__c
                WHERE Id = :highValue.invoiceId
            ];
            invoice.Status__c = 'Approved';
            Boolean blocked = false;
            try {
                update invoice;
            } catch (DmlException e) {
                blocked = true;
            }
            System.assert(blocked, 'Sem a permissão da diretoria, edição direta deve ser bloqueada.');
            invoice = [
                SELECT Id, Status__c, TotalAmount__c
                FROM NfeInvoice__c
                WHERE Id = :highValue.invoiceId
            ];
            System.assertEquals('UnderReview', invoice.Status__c);

            NfeInvoice__c lowInvoice = [
                SELECT Id, Supplier__c
                FROM NfeInvoice__c
                WHERE Id = :imported.invoiceId
            ];
            PurchaseOrder__c order = new PurchaseOrder__c(
                Supplier__c = lowInvoice.Supplier__c,
                Status__c = 'Open',
                TotalAmount__c = 60
            );
            insert order;
            NfeReviewResult linked = NfeInvoiceReviewService.linkPurchaseOrder(
                imported.invoiceId,
                order.Id
            );
            System.assertEquals(order.Id, linked.purchaseOrderId);

            NfeInvoice__c forged = [
                SELECT Id, PurchaseOrderCheck__c
                FROM NfeInvoice__c
                WHERE Id = :imported.invoiceId
            ];
            forged.PurchaseOrderCheck__c = 'Conferência conforme';
            Boolean orderFieldBlocked = false;
            try {
                update forged;
            } catch (DmlException e) {
                orderFieldBlocked = true;
            }
            System.assert(orderFieldBlocked, 'Campos do pedido não devem ser editáveis diretamente.');

            review = NfeInvoiceReviewService.approveInvoice(imported.invoiceId);
            System.assertEquals('Approved', review.status);
        }
    }
}
