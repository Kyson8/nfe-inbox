public with sharing class NfeInvoiceService {
    public static NfeImportResult previewXml(String xmlContent) {
        NfeXmlParser.ParsedInvoice parsed = NfeXmlParser.parse(xmlContent);
        NfeInvoice__c existing = findExisting(parsed.accessKey);
        if (existing != null) {
            NfeImportResult result = resultFromExisting(existing, null);
            result.message = 'Esta NF-e já foi importada como ' + existing.Name + '.';
            return result;
        }
        NfeImportResult result = baseResult(parsed, null);
        result.message = 'NF-e pronta para importar.';
        return result;
    }

    public static NfeImportResult importXml(String xmlContent, String fileName) {
        NfeXmlParser.ParsedInvoice parsed = NfeXmlParser.parse(xmlContent);

        NfeInvoice__c existing = findExisting(parsed.accessKey);
        if (existing != null) {
            NfeImportResult result = resultFromExisting(existing, fileName);
            result.message =
                'Esta NF-e já foi importada como ' +
                existing.Name +
                '. Nenhum novo registro foi criado.';
            return result;
        }

        Account supplier = findOrCreateSupplier(parsed);
        Decimal itemsSum = sumItems(parsed);
        Decimal difference = itemsSum - parsed.productsTotal;
        Boolean isDivergent = absolute(difference) > 0.01;

        NfeInvoice__c invoice = new NfeInvoice__c();
        invoice.AccessKey__c = parsed.accessKey;
        invoice.Supplier__c = supplier.Id;
        invoice.SupplierCNPJ__c = parsed.supplierCnpj;
        invoice.Number__c = parsed.invoiceNumber;
        invoice.Series__c = parsed.series;
        invoice.IssueDate__c = parsed.issueDate;
        invoice.TotalAmount__c = parsed.totalAmount;
        invoice.ProductsTotal__c = parsed.productsTotal;
        invoice.XmlFileName__c = normalizedFileName(fileName);
        invoice.Status__c = 'Received';
        if (isDivergent) {
            invoice.Status__c = 'WithDivergence';
            invoice.HasOpenDivergence__c = true;
            invoice.DivergenceReason__c =
                'A soma dos itens (' +
                itemsSum.setScale(2) +
                ') difere do valor dos produtos da NF-e (' +
                parsed.productsTotal.setScale(2) +
                ').';
        }

        try {
            // Import controlado: usuários do inbox não têm Create no objeto para esconder "Novo".
            insert as system invoice;
        } catch (DmlException e) {
            NfeInvoice__c raced = findExisting(parsed.accessKey);
            if (raced != null) {
                NfeImportResult result = resultFromExisting(raced, fileName);
                result.message =
                    'Esta NF-e já foi importada como ' +
                    raced.Name +
                    '. Nenhum novo registro foi criado.';
                return result;
            }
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
        insert as system lineItems;

        attachOriginalXml(invoice.Id, fileName, xmlContent);

        NfeInvoice__c saved = [
            SELECT
                Id,
                Name,
                Status__c,
                DivergenceReason__c,
                CreatedDate,
                CreatedBy.Name
            FROM NfeInvoice__c
            WHERE Id = :invoice.Id
            LIMIT 1
        ];

        NfeImportResult result = baseResult(parsed, fileName);
        applyExisting(result, saved);
        result.duplicate = false;
        result.message = isDivergent
            ? 'NF-e importada com divergência entre a soma dos itens e o valor dos produtos da nota.'
            : 'NF-e importada com sucesso.';
        return result;
    }

    private static Decimal sumItems(NfeXmlParser.ParsedInvoice parsed) {
        Decimal total = 0;
        for (NfeXmlParser.ParsedItem parsedItem : parsed.items) {
            if (parsedItem.lineTotal != null) {
                total += parsedItem.lineTotal;
            }
        }
        return total;
    }

    private static Decimal absolute(Decimal value) {
        return value < 0 ? -value : value;
    }

    private static NfeImportResult baseResult(
        NfeXmlParser.ParsedInvoice parsed,
        String fileName
    ) {
        NfeImportResult result = new NfeImportResult();
        result.accessKey = parsed.accessKey;
        result.invoiceNumber = parsed.invoiceNumber;
        result.series = parsed.series;
        result.issueDate = parsed.issueDate;
        result.supplierName = parsed.supplierName;
        result.totalAmount = parsed.totalAmount;
        result.productsTotal = parsed.productsTotal;
        result.fileName = fileName;

        List<NfeImportItem> viewItems = new List<NfeImportItem>();
        Decimal itemsSum = 0;
        Integer position = 0;
        for (NfeXmlParser.ParsedItem parsedItem : parsed.items) {
            position++;
            NfeImportItem item = new NfeImportItem();
            item.key = String.valueOf(position);
            item.productCode = parsedItem.productCode;
            item.description = parsedItem.description;
            item.quantity = parsedItem.quantity;
            item.unitPrice = parsedItem.unitPrice;
            item.lineTotal = parsedItem.lineTotal;
            viewItems.add(item);
            if (parsedItem.lineTotal != null) {
                itemsSum += parsedItem.lineTotal;
            }
        }
        result.items = viewItems;
        result.itemCount = viewItems.size();
        result.itemsTotal = itemsSum;
        result.differenceAmount = itemsSum - parsed.productsTotal;
        result.duplicate = false;
        return result;
    }

    private static void applyExisting(NfeImportResult result, NfeInvoice__c invoice) {
        result.invoiceId = invoice.Id;
        result.invoiceName = invoice.Name;
        result.status = invoice.Status__c;
        result.statusLabel = statusLabel(invoice.Status__c);
        result.divergenceReason = invoice.DivergenceReason__c;
        result.createdDate = invoice.CreatedDate;
        result.createdByName = invoice.CreatedBy == null ? null : invoice.CreatedBy.Name;
    }

    private static NfeImportResult resultFromExisting(
        NfeInvoice__c invoice,
        String fileName
    ) {
        NfeImportResult result = new NfeImportResult();
        applyExisting(result, invoice);
        result.duplicate = true;
        result.accessKey = invoice.AccessKey__c;
        result.invoiceNumber = invoice.Number__c;
        result.series = invoice.Series__c;
        result.issueDate = invoice.IssueDate__c;
        result.supplierName = invoice.Supplier__r == null ? null : invoice.Supplier__r.Name;
        result.totalAmount = invoice.TotalAmount__c;
        result.productsTotal = invoice.ProductsTotal__c;
        result.fileName = fileName;

        List<NfeImportItem> items = new List<NfeImportItem>();
        Decimal itemsSum = 0;
        Integer position = 0;
        for (NfeInvoiceItem__c row : [
            SELECT
                ProductCode__c,
                Description__c,
                Quantity__c,
                UnitPrice__c,
                LineTotal__c
            FROM NfeInvoiceItem__c
            WHERE Invoice__c = :invoice.Id
            ORDER BY Name
        ]) {
            position++;
            NfeImportItem item = new NfeImportItem();
            item.key = String.valueOf(position);
            item.productCode = row.ProductCode__c;
            item.description = row.Description__c;
            item.quantity = row.Quantity__c;
            item.unitPrice = row.UnitPrice__c;
            item.lineTotal = row.LineTotal__c;
            items.add(item);
            if (row.LineTotal__c != null) {
                itemsSum += row.LineTotal__c;
            }
        }
        result.items = items;
        result.itemCount = items.size();
        result.itemsTotal = itemsSum;
        Decimal productsTotal = invoice.ProductsTotal__c == null
            ? 0
            : invoice.ProductsTotal__c;
        result.differenceAmount = itemsSum - productsTotal;
        return result;
    }

    private static NfeInvoice__c findExisting(String accessKey) {
        List<NfeInvoice__c> existing = [
            SELECT
                Id,
                Name,
                Status__c,
                DivergenceReason__c,
                CreatedDate,
                CreatedBy.Name,
                AccessKey__c,
                Number__c,
                Series__c,
                IssueDate__c,
                TotalAmount__c,
                ProductsTotal__c,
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
        try {
            insert supplier;
        } catch (DmlException e) {
            List<Account> raced = [
                SELECT Id, Name
                FROM Account
                WHERE CNPJ__c = :parsed.supplierCnpj
                LIMIT 1
            ];
            if (raced.isEmpty()) {
                throw e;
            }
            return raced[0];
        }
        return supplier;
    }

    private static String normalizedFileName(String fileName) {
        String value = String.isBlank(fileName) ? 'nf-e.xml' : fileName.trim();
        return value.length() > 255 ? value.substring(0, 255) : value;
    }

    private static void attachOriginalXml(Id invoiceId, String fileName, String xmlContent) {
        String safeName = normalizedFileName(fileName);
        ContentVersion version = new ContentVersion();
        version.Title = safeName;
        version.PathOnClient = safeName;
        version.VersionData = Blob.valueOf(xmlContent);
        version.Description = 'XML original importado pelo NF-e Inbox';
        insert version;

        version = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :version.Id
            LIMIT 1
        ];
        ContentDocumentLink link = new ContentDocumentLink();
        link.LinkedEntityId = invoiceId;
        link.ContentDocumentId = version.ContentDocumentId;
        link.ShareType = 'V';
        link.Visibility = 'AllUsers';
        insert link;
    }

    public static String statusLabel(String status) {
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
        if (status == 'Rejected') {
            return 'Rejeitada';
        }
        return status;
    }
}
