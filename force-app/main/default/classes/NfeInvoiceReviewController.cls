public with sharing class NfeInvoiceReviewController {
    @AuraEnabled
    public static NfeReviewResult getReview(Id invoiceId) {
        try {
            return NfeInvoiceReviewService.getReview(invoiceId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static NfeReviewResult startReview(Id invoiceId) {
        try {
            return NfeInvoiceReviewService.startReview(invoiceId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static NfeReviewResult approveInvoice(Id invoiceId) {
        try {
            return NfeInvoiceReviewService.approveInvoice(invoiceId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static NfeReviewResult rejectInvoice(Id invoiceId, String reason) {
        try {
            return NfeInvoiceReviewService.rejectInvoice(invoiceId, reason);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static NfeReviewResult linkPurchaseOrder(Id invoiceId, Id purchaseOrderId) {
        try {
            return NfeInvoiceReviewService.linkPurchaseOrder(invoiceId, purchaseOrderId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static NfeOrderSearchResult searchPurchaseOrders(Id invoiceId, String term) {
        try {
            return NfeInvoiceReviewService.searchPurchaseOrders(invoiceId, term);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
