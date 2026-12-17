public with sharing class NfeInvoiceController {
    @AuraEnabled
    public static NfeImportResult previewXml(String xmlContent) {
        try {
            return NfeInvoiceService.previewXml(xmlContent);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static NfeImportResult importXml(String xmlContent, String fileName) {
        try {
            return NfeInvoiceService.importXml(xmlContent, fileName);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
