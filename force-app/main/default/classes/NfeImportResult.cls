public class NfeImportResult {
    @AuraEnabled
    public String invoiceId { get; set; }
    @AuraEnabled
    public String invoiceName { get; set; }
    @AuraEnabled
    public String supplierName { get; set; }
    @AuraEnabled
    public String status { get; set; }
    @AuraEnabled
    public String statusLabel { get; set; }
    @AuraEnabled
    public Decimal totalAmount { get; set; }
    @AuraEnabled
    public Decimal productsTotal { get; set; }
    @AuraEnabled
    public Integer itemCount { get; set; }
    @AuraEnabled
    public Boolean duplicate { get; set; }
    @AuraEnabled
    public String message { get; set; }
    @AuraEnabled
    public String divergenceReason { get; set; }
    @AuraEnabled
    public String fileName { get; set; }
    @AuraEnabled
    public String accessKey { get; set; }
    @AuraEnabled
    public String invoiceNumber { get; set; }
    @AuraEnabled
    public String series { get; set; }
    @AuraEnabled
    public Date issueDate { get; set; }
    @AuraEnabled
    public List<NfeImportItem> items { get; set; }
    @AuraEnabled
    public Decimal itemsTotal { get; set; }
    @AuraEnabled
    public Decimal differenceAmount { get; set; }
    @AuraEnabled
    public String createdByName { get; set; }
    @AuraEnabled
    public Datetime createdDate { get; set; }
}
