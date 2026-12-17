public class NfeImportItem {
    @AuraEnabled
    public String key { get; set; }
    @AuraEnabled
    public String productCode { get; set; }
    @AuraEnabled
    public String description { get; set; }
    @AuraEnabled
    public Decimal quantity { get; set; }
    @AuraEnabled
    public Decimal unitPrice { get; set; }
    @AuraEnabled
    public Decimal lineTotal { get; set; }
}
