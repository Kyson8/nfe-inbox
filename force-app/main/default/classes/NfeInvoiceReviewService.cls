public with sharing class NfeInvoiceReviewService {
    public class NfeReviewException extends Exception {}

    public static final Decimal DIRECTOR_THRESHOLD = 5000;
    public static final Decimal PRICE_TOLERANCE_PERCENT = 2;

    public static NfeReviewResult getReview(Id invoiceId) {
        return buildResult(loadInvoice(invoiceId));
    }

    public static NfeReviewResult startReview(Id invoiceId) {
        NfeInvoice__c invoice = loadInvoice(invoiceId);
        if (invoice.Status__c != 'Received') {
            throw new NfeReviewException(
                'Só é possível iniciar conferência de uma nota com status Recebida.'
            );
        }
        invoice.Status__c = 'UnderReview';
        update invoice;
        return getReview(invoiceId);
    }

    public static NfeReviewResult approveInvoice(Id invoiceId) {
        NfeInvoice__c invoice = loadInvoice(invoiceId);
        if (invoice.Status__c != 'UnderReview') {
            throw new NfeReviewException('Inicie a conferência antes de aprovar.');
        }
        if (!String.isBlank(invoice.DivergenceReason__c)) {
            throw new NfeReviewException('Resolva a divergência de valores antes de aprovar.');
        }
        if (
            invoice.TotalAmount__c > DIRECTOR_THRESHOLD &&
            !FeatureManagement.checkPermission('Nfe_Inbox_Diretoria')
        ) {
            throw new NfeReviewException(
                'Esta NF-e exige aprovação da diretoria (valor acima de R$ 5.000,00).'
            );
        }
        invoice.Status__c = 'Approved';
        invoice.ApprovedAt__c = Datetime.now();
        invoice.ApprovedBy__c = UserInfo.getUserId();
        update invoice;
        return getReview(invoiceId);
    }

    public static NfeReviewResult rejectInvoice(Id invoiceId, String reason) {
        if (String.isBlank(reason)) {
            throw new NfeReviewException('Informe o motivo da rejeição.');
        }
        NfeInvoice__c invoice = loadInvoice(invoiceId);
        if (
            invoice.Status__c != 'Received' &&
            invoice.Status__c != 'UnderReview' &&
            invoice.Status__c != 'WithDivergence'
        ) {
            throw new NfeReviewException(
                'Só é possível rejeitar notas com status Recebida, Em conferência ou Com divergência.'
            );
        }
        invoice.Status__c = 'Rejected';
        invoice.RejectionReason__c = reason.trim();
        invoice.ApprovedAt__c = null;
        invoice.ApprovedBy__c = null;
        update invoice;
        return getReview(invoiceId);
    }

    public static NfeReviewResult linkPurchaseOrder(Id invoiceId, Id purchaseOrderId) {
        NfeInvoice__c invoice = loadInvoice(invoiceId);
        if (invoice.Status__c == 'Approved' || invoice.Status__c == 'Rejected') {
            throw new NfeReviewException(
                'Não é possível alterar o pedido de uma nota já aprovada ou rejeitada.'
            );
        }
        List<PurchaseOrder__c> orders = [
            SELECT Id, Name, Supplier__c
            FROM PurchaseOrder__c
            WHERE Id = :purchaseOrderId
            LIMIT 1
        ];
        if (orders.isEmpty()) {
            throw new NfeReviewException('Pedido de compra não encontrado.');
        }
        if (orders[0].Supplier__c != invoice.Supplier__c) {
            throw new NfeReviewException('O pedido de compra é de outro fornecedor.');
        }
        invoice.PurchaseOrder__c = orders[0].Id;
        invoice.PurchaseOrderCheck__c =
            'Pedido ' +
            orders[0].Name +
            ': ' +
            compareWithPurchaseOrder(invoice.Id, orders[0].Id);
        update invoice;
        return getReview(invoiceId);
    }

    private static NfeInvoice__c loadInvoice(Id invoiceId) {
        return [
            SELECT
                Id,
                Name,
                Status__c,
                Supplier__c,
                Supplier__r.Name,
                TotalAmount__c,
                ProductsTotal__c,
                DivergenceReason__c,
                RejectionReason__c,
                AccessKey__c,
                Number__c,
                Series__c,
                IssueDate__c,
                XmlFileName__c,
                PurchaseOrder__c,
                PurchaseOrder__r.Name,
                PurchaseOrderCheck__c,
                ApprovedAt__c,
                ApprovedBy__r.Name,
                CreatedBy.Name
            FROM NfeInvoice__c
            WHERE Id = :invoiceId
            LIMIT 1
        ];
    }

    private static NfeReviewResult buildResult(NfeInvoice__c invoice) {
        NfeReviewResult result = new NfeReviewResult();
        result.invoiceId = invoice.Id;
        result.invoiceName = invoice.Name;
        result.status = invoice.Status__c;
        result.statusLabel = NfeInvoiceService.statusLabel(invoice.Status__c);
        result.supplierName = invoice.Supplier__r == null ? null : invoice.Supplier__r.Name;
        result.totalAmount = invoice.TotalAmount__c;
        result.productsTotal = invoice.ProductsTotal__c;
        result.divergenceReason = invoice.DivergenceReason__c;
        result.rejectionReason = invoice.RejectionReason__c;
        result.accessKey = invoice.AccessKey__c;
        result.fileName = invoice.XmlFileName__c;
        result.invoiceNumber = invoice.Number__c;
        result.series = invoice.Series__c;
        result.issueDate = invoice.IssueDate__c;
        result.approvedAt = invoice.ApprovedAt__c;
        result.approvedByName = invoice.ApprovedBy__r == null
            ? null
            : invoice.ApprovedBy__r.Name;

        List<NfeImportItem> viewItems = new List<NfeImportItem>();
        Decimal itemsSum = 0;
        Integer position = 0;
        for (NfeInvoiceItem__c row : [
            SELECT
                Id,
                ProductCode__c,
                Description__c,
                Ncm__c,
                Cfop__c,
                Unit__c,
                Quantity__c,
                UnitPrice__c,
                LineTotal__c
            FROM NfeInvoiceItem__c
            WHERE Invoice__c = :invoice.Id
            ORDER BY Name
        ]) {
            position++;
            NfeImportItem item = new NfeImportItem();
            item.key = row.Id;
            item.itemId = row.Id;
            item.productCode = row.ProductCode__c;
            item.description = row.Description__c;
            item.ncm = row.Ncm__c;
            item.cfop = row.Cfop__c;
            item.unit = row.Unit__c;
            item.quantity = row.Quantity__c;
            item.unitPrice = row.UnitPrice__c;
            item.lineTotal = row.LineTotal__c;
            viewItems.add(item);
            if (row.LineTotal__c != null) {
                itemsSum += row.LineTotal__c;
            }
        }
        result.items = viewItems;
        result.itemsTotal = itemsSum;
        Decimal productsTotal = invoice.ProductsTotal__c == null
            ? 0
            : invoice.ProductsTotal__c;
        result.differenceAmount = itemsSum - productsTotal;

        result.purchaseOrderId = invoice.PurchaseOrder__c;
        result.purchaseOrderName = invoice.PurchaseOrder__r == null
            ? null
            : invoice.PurchaseOrder__r.Name;
        result.purchaseOrderCheck = invoice.PurchaseOrderCheck__c;

        List<NfeOption> orderOptions = new List<NfeOption>();
        for (PurchaseOrder__c order : [
            SELECT Id, Name, TotalAmount__c
            FROM PurchaseOrder__c
            WHERE Supplier__c = :invoice.Supplier__c
            ORDER BY CreatedDate DESC
            LIMIT 200
        ]) {
            NfeOption option = new NfeOption();
            option.value = order.Id;
            option.label = order.Name + ' — ' + formatMoneyBR(order.TotalAmount__c);
            orderOptions.add(option);
        }
        result.purchaseOrderOptions = orderOptions;

        Boolean needsDirector =
            invoice.TotalAmount__c != null &&
            invoice.TotalAmount__c > DIRECTOR_THRESHOLD;
        Boolean hasDirectorPermission = FeatureManagement.checkPermission(
            'Nfe_Inbox_Diretoria'
        );
        result.needsDirectorApproval = needsDirector;
        result.approvalLevel = needsDirector ? 'Diretoria' : 'Gestão';
        result.canStartReview = invoice.Status__c == 'Received';
        result.canApprove =
            invoice.Status__c == 'UnderReview' &&
            String.isBlank(invoice.DivergenceReason__c) &&
            (!needsDirector || hasDirectorPermission);
        result.canReject =
            invoice.Status__c == 'Received' ||
            invoice.Status__c == 'UnderReview' ||
            invoice.Status__c == 'WithDivergence';
        result.canLinkPurchaseOrder =
            invoice.Status__c != 'Approved' && invoice.Status__c != 'Rejected';

        if (invoice.Status__c == 'WithDivergence') {
            result.approvalMessage =
                'Nota com divergência de valores. Rejeite ou corrija a divergência antes de aprovar.';
        } else if (needsDirector && !hasDirectorPermission) {
            result.approvalMessage =
                'Valor acima de R$ 5.000,00: a aprovação exige a permissão da diretoria.';
        } else if (
            invoice.Status__c == 'UnderReview' &&
            !String.isBlank(invoice.DivergenceReason__c)
        ) {
            result.approvalMessage =
                'Existe divergência de valores. Resolva-a antes de aprovar.';
        } else {
            result.approvalMessage = '';
        }
        return result;
    }

    private static String compareWithPurchaseOrder(Id invoiceId, Id purchaseOrderId) {
        Map<String, Decimal> orderQtyByCode = new Map<String, Decimal>();
        Map<String, Decimal> orderPriceByCode = new Map<String, Decimal>();
        for (PurchaseOrderItem__c item : [
            SELECT ProductCode__c, Quantity__c, UnitPrice__c
            FROM PurchaseOrderItem__c
            WHERE PurchaseOrder__c = :purchaseOrderId
        ]) {
            String code = normalizeCode(item.ProductCode__c);
            if (String.isBlank(code)) {
                continue;
            }
            Decimal qty = item.Quantity__c == null ? 0 : item.Quantity__c;
            orderQtyByCode.put(
                code,
                orderQtyByCode.containsKey(code)
                    ? orderQtyByCode.get(code) + qty
                    : qty
            );
            if (!orderPriceByCode.containsKey(code) && item.UnitPrice__c != null) {
                orderPriceByCode.put(code, item.UnitPrice__c);
            }
        }

        Map<String, Decimal> invoiceQtyByCode = new Map<String, Decimal>();
        Map<String, Decimal> invoicePriceByCode = new Map<String, Decimal>();
        for (NfeInvoiceItem__c item : [
            SELECT ProductCode__c, Quantity__c, UnitPrice__c
            FROM NfeInvoiceItem__c
            WHERE Invoice__c = :invoiceId
        ]) {
            String code = normalizeCode(item.ProductCode__c);
            if (String.isBlank(code)) {
                continue;
            }
            Decimal qty = item.Quantity__c == null ? 0 : item.Quantity__c;
            invoiceQtyByCode.put(
                code,
                invoiceQtyByCode.containsKey(code)
                    ? invoiceQtyByCode.get(code) + qty
                    : qty
            );
            if (!invoicePriceByCode.containsKey(code) && item.UnitPrice__c != null) {
                invoicePriceByCode.put(code, item.UnitPrice__c);
            }
        }

        List<String> issues = new List<String>();
        for (String code : invoiceQtyByCode.keySet()) {
            if (!orderQtyByCode.containsKey(code)) {
                issues.add('Item fora do pedido: ' + code);
                continue;
            }
            if (invoiceQtyByCode.get(code) != orderQtyByCode.get(code)) {
                issues.add(
                    'Quantidade diferente em ' +
                    code +
                    ': nota ' +
                    formatQuantity(invoiceQtyByCode.get(code)) +
                    ' x pedido ' +
                    formatQuantity(orderQtyByCode.get(code))
                );
            }
            Decimal invoicePrice = invoicePriceByCode.get(code);
            Decimal orderPrice = orderPriceByCode.get(code);
            if (invoicePrice != null && orderPrice != null && orderPrice != 0) {
                Decimal percent = ((invoicePrice - orderPrice) / orderPrice) * 100;
                if (absolute(percent) > PRICE_TOLERANCE_PERCENT) {
                    issues.add(
                        'Preço diferente em ' +
                        code +
                        ': nota ' +
                        formatMoneyBR(invoicePrice) +
                        ' x pedido ' +
                        formatMoneyBR(orderPrice)
                    );
                }
            }
        }

        for (String code : orderQtyByCode.keySet()) {
            if (!invoiceQtyByCode.containsKey(code)) {
                issues.add('Item do pedido ausente na nota: ' + code);
            }
        }

        if (issues.isEmpty()) {
            return 'Conferência conforme: quantidades iguais e preços dentro da tolerância de 2%.';
        }
        return 'Conferência com divergência(s): ' + String.join(issues, ' | ');
    }

    private static String normalizeCode(String value) {
        return String.isBlank(value) ? '' : value.trim().toUpperCase();
    }

    private static String formatQuantity(Decimal value) {
        if (value == null) {
            return '0';
        }
        String text = String.valueOf(value);
        if (text.contains('.')) {
            text = text.replaceAll('0+$', '');
            if (text.endsWith('.')) {
                text = text.substring(0, text.length() - 1);
            }
        }
        return text.replace('.', ',');
    }

    private static String formatMoneyBR(Decimal value) {
        Decimal amount = value == null ? 0 : value.setScale(2);
        return 'R$ ' + String.valueOf(amount).replace('.', ',');
    }

    private static Decimal absolute(Decimal value) {
        return value < 0 ? -value : value;
    }
}
