public class NfeDashboardData {
    @AuraEnabled
    public Integer totalCount { get; set; }
    @AuraEnabled
    public Decimal totalAmount { get; set; }
    @AuraEnabled
    public Integer pendingCount { get; set; }
    @AuraEnabled
    public Decimal pendingAmount { get; set; }
    @AuraEnabled
    public Integer divergentCount { get; set; }
    @AuraEnabled
    public Integer approvedCount { get; set; }
    @AuraEnabled
    public Integer rejectedCount { get; set; }
    @AuraEnabled
    public Decimal averageApprovalHours { get; set; }
    @AuraEnabled
    public List<String> topSuppliers { get; set; }
    @AuraEnabled
    public List<String> recentDivergences { get; set; }
}
