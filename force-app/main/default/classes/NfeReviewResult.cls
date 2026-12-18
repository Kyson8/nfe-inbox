public class NfeReviewResult {
    @AuraEnabled
    public String invoiceId { get; set; }
    @AuraEnabled
    public String invoiceName { get; set; }
    @AuraEnabled
    public String status { get; set; }
    @AuraEnabled
    public String statusLabel { get; set; }
    @AuraEnabled
    public String supplierName { get; set; }
    @AuraEnabled
    public Decimal totalAmount { get; set; }
    @AuraEnabled
    public Decimal productsTotal { get; set; }
    @AuraEnabled
    public Decimal itemsTotal { get; set; }
    @AuraEnabled
    public Decimal differenceAmount { get; set; }
    @AuraEnabled
    public String divergenceReason { get; set; }
    @AuraEnabled
    public String rejectionReason { get; set; }
    @AuraEnabled
    public String accessKey { get; set; }
    @AuraEnabled
    public String fileName { get; set; }
    @AuraEnabled
    public String invoiceNumber { get; set; }
    @AuraEnabled
    public String series { get; set; }
    @AuraEnabled
    public Date issueDate { get; set; }
    @AuraEnabled
    public List<NfeImportItem> items { get; set; }
    @AuraEnabled
    public String purchaseOrderId { get; set; }
    @AuraEnabled
    public String purchaseOrderCheck { get; set; }
    @AuraEnabled
    public List<NfeOption> purchaseOrderOptions { get; set; }
    @AuraEnabled
    public Boolean purchaseOrderOptionsTruncated { get; set; }
    @AuraEnabled
    public String approvalLevel { get; set; }
    @AuraEnabled
    public Boolean needsDirectorApproval { get; set; }
    @AuraEnabled
    public Boolean canStartReview { get; set; }
    @AuraEnabled
    public Boolean canApprove { get; set; }
    @AuraEnabled
    public Boolean canReject { get; set; }
    @AuraEnabled
    public Boolean canLinkPurchaseOrder { get; set; }
    @AuraEnabled
    public String approvalMessage { get; set; }
    @AuraEnabled
    public Datetime approvedAt { get; set; }
    @AuraEnabled
    public String approvedByName { get; set; }
}
