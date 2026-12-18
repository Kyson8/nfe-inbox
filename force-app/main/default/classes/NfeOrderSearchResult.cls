public class NfeOrderSearchResult {
    @AuraEnabled
    public List<NfeOption> options { get; set; }
    @AuraEnabled
    public Boolean truncated { get; set; }
}
