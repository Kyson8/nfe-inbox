public with sharing class NfeInvoiceService {
    public static NfeImportResult importXml(String xmlContent, String fileName) {
        NfeXmlParser.ParsedInvoice parsed = NfeXmlParser.parse(xmlContent);

        NfeInvoice__c existing = findExisting(parsed.accessKey);
        if (existing != null) {
            NfeImportResult duplicateResult = buildResult(existing, countItems(existing.Id), true);
            duplicateResult.message =
                'Esta NF-e já foi importada como ' +
                existing.Name +
                '. Nenhum novo registro foi criado.';
            duplicateResult.fileName = fileName;
            duplicateResult.accessKey = parsed.accessKey;
            return duplicateResult;
        }

        Account supplier = findOrCreateSupplier(parsed);
        Decimal itemsSum = 0;
        for (NfeXmlParser.ParsedItem parsedItem : parsed.items) {
            itemsSum += parsedItem.lineTotal;
        }
        Decimal difference = itemsSum - parsed.productsTotal;
        if (difference < 0) {
            difference = -difference;
        }
        Boolean isDivergent = difference > 0.01;

        NfeInvoice__c invoice = new NfeInvoice__c();
        invoice.AccessKey__c = parsed.accessKey;
        invoice.Supplier__c = supplier.Id;
        invoice.SupplierCNPJ__c = parsed.supplierCnpj;
        invoice.Number__c = parsed.invoiceNumber;
        invoice.Series__c = parsed.series;
        invoice.IssueDate__c = parsed.issueDate;
        invoice.TotalAmount__c = parsed.totalAmount;
        invoice.ProductsTotal__c = parsed.productsTotal;
        invoice.XmlFileName__c = String.isBlank(fileName)
            ? null
            : fileName.substring(0, Math.min(255, fileName.length()));
        invoice.Status__c = 'Received';
        if (isDivergent) {
            invoice.Status__c = 'WithDivergence';
            invoice.DivergenceReason__c =
                'A soma dos itens (' +
                itemsSum.setScale(2) +
                ') difere do valor dos produtos da NF-e (' +
                parsed.productsTotal.setScale(2) +
                ').';
        }

        try {
            insert invoice;
        } catch (DmlException e) {
            throw new NfeXmlParser.NfeXmlException(
                'Não foi possível salvar a NF-e: ' + e.getDmlMessage(0)
            );
        }

        List<NfeInvoiceItem__c> lineItems = new List<NfeInvoiceItem__c>();
        for (NfeXmlParser.ParsedItem parsedItem : parsed.items) {
            NfeInvoiceItem__c line = new NfeInvoiceItem__c();
            line.Invoice__c = invoice.Id;
            line.ProductCode__c = parsedItem.productCode;
            line.Description__c = parsedItem.description;
            line.Ncm__c = parsedItem.ncm;
            line.Cfop__c = parsedItem.cfop;
            line.Unit__c = parsedItem.unit;
            line.Quantity__c = parsedItem.quantity;
            line.UnitPrice__c = parsedItem.unitPrice;
            line.LineTotal__c = parsedItem.lineTotal;
            lineItems.add(line);
        }
        insert lineItems;

        NfeInvoice__c saved = [
            SELECT
                Id,
                Name,
                Status__c,
                TotalAmount__c,
                ProductsTotal__c,
                DivergenceReason__c,
                Supplier__r.Name
            FROM NfeInvoice__c
            WHERE Id = :invoice.Id
            LIMIT 1
        ];
        NfeImportResult result = buildResult(saved, lineItems.size(), false);
        result.message = isDivergent
            ? 'NF-e importada com divergência entre a soma dos itens e o valor dos produtos da nota.'
            : 'NF-e importada com sucesso.';
        result.fileName = fileName;
        result.accessKey = parsed.accessKey;
        return result;
    }

    private static NfeInvoice__c findExisting(String accessKey) {
        List<NfeInvoice__c> existing = [
            SELECT
                Id,
                Name,
                Status__c,
                TotalAmount__c,
                ProductsTotal__c,
                DivergenceReason__c,
                Supplier__r.Name
            FROM NfeInvoice__c
            WHERE AccessKey__c = :accessKey
            LIMIT 1
        ];
        return existing.isEmpty() ? null : existing[0];
    }

    private static Account findOrCreateSupplier(NfeXmlParser.ParsedInvoice parsed) {
        List<Account> suppliers = [
            SELECT Id, Name
            FROM Account
            WHERE CNPJ__c = :parsed.supplierCnpj
            LIMIT 1
        ];
        if (!suppliers.isEmpty()) {
            return suppliers[0];
        }
        Account supplier = new Account(
            Name = parsed.supplierName,
            CNPJ__c = parsed.supplierCnpj
        );
        insert supplier;
        return supplier;
    }

    private static Integer countItems(Id invoiceId) {
        return [SELECT COUNT() FROM NfeInvoiceItem__c WHERE Invoice__c = :invoiceId];
    }

    private static NfeImportResult buildResult(
        NfeInvoice__c invoice,
        Integer itemCount,
        Boolean duplicate
    ) {
        NfeImportResult result = new NfeImportResult();
        result.invoiceId = invoice.Id;
        result.invoiceName = invoice.Name;
        result.supplierName = invoice.Supplier__r == null ? null : invoice.Supplier__r.Name;
        result.status = invoice.Status__c;
        result.statusLabel = statusLabel(invoice.Status__c);
        result.totalAmount = invoice.TotalAmount__c;
        result.productsTotal = invoice.ProductsTotal__c;
        result.itemCount = itemCount;
        result.duplicate = duplicate;
        result.divergenceReason = invoice.DivergenceReason__c;
        return result;
    }

    private static String statusLabel(String status) {
        if (status == 'Received') {
            return 'Recebida';
        }
        if (status == 'UnderReview') {
            return 'Em conferência';
        }
        if (status == 'Approved') {
            return 'Aprovada';
        }
        if (status == 'WithDivergence') {
            return 'Com divergência';
        }
        return status;
    }
}
