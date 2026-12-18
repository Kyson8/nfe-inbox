public with sharing class NfeDashboardController {
    @AuraEnabled(cacheable=true)
    public static NfeDashboardData getData() {
        NfeDashboardData data = new NfeDashboardData();
        data.totalCount = 0;
        data.totalAmount = 0;
        data.pendingCount = 0;
        data.pendingAmount = 0;
        data.divergentCount = 0;
        data.approvedCount = 0;
        data.rejectedCount = 0;
        data.averageApprovalHours = 0;
        data.topSuppliers = new List<String>();
        data.recentDivergences = new List<String>();

        List<NfeInvoice__c> invoices = [
            SELECT
                Id,
                Name,
                Status__c,
                Supplier__r.Name,
                TotalAmount__c,
                ApprovedAt__c,
                CreatedDate,
                HasOpenDivergence__c
            FROM NfeInvoice__c
            ORDER BY CreatedDate DESC
            LIMIT 5000
        ];

        Map<String, Decimal> supplierAmount = new Map<String, Decimal>();
        Map<String, Integer> supplierCount = new Map<String, Integer>();
        Decimal totalApprovalMs = 0;
        Integer approvedWithDate = 0;

        for (NfeInvoice__c invoice : invoices) {
            Decimal amount = invoice.TotalAmount__c == null ? 0 : invoice.TotalAmount__c;
            data.totalCount++;
            data.totalAmount += amount;

            if (invoice.Status__c == 'Approved') {
                data.approvedCount++;
            } else if (invoice.Status__c == 'Rejected') {
                data.rejectedCount++;
            } else if (invoice.HasOpenDivergence__c) {
                data.divergentCount++;
                if (data.recentDivergences.size() < 5) {
                    data.recentDivergences.add(
                        invoice.Name +
                        ' — ' +
                        (invoice.Supplier__r == null ? 'Sem fornecedor' : invoice.Supplier__r.Name)
                    );
                }
            } else if (invoice.Status__c == 'Received' || invoice.Status__c == 'UnderReview') {
                data.pendingCount++;
                data.pendingAmount += amount;
            }

            if (invoice.ApprovedAt__c != null) {
                Decimal elapsedMs =
                    invoice.ApprovedAt__c.getTime() - invoice.CreatedDate.getTime();
                totalApprovalMs += elapsedMs;
                approvedWithDate++;
            }

            String supplierName = invoice.Supplier__r == null
                ? 'Sem fornecedor'
                : invoice.Supplier__r.Name;
            supplierAmount.put(
                supplierName,
                supplierAmount.containsKey(supplierName)
                    ? supplierAmount.get(supplierName) + amount
                    : amount
            );
            supplierCount.put(
                supplierName,
                supplierCount.containsKey(supplierName)
                    ? supplierCount.get(supplierName) + 1
                    : 1
            );
        }

        if (approvedWithDate > 0) {
            data.averageApprovalHours =
                (totalApprovalMs / 3600000.0) / approvedWithDate;
        }

        Set<String> remaining = new Set<String>(supplierAmount.keySet());
        for (Integer i = 0; i < 5 && !remaining.isEmpty(); i++) {
            String bestName = null;
            Decimal bestAmount = -1;
            for (String name : remaining) {
                if (supplierAmount.get(name) > bestAmount) {
                    bestAmount = supplierAmount.get(name);
                    bestName = name;
                }
            }
            if (bestName == null) {
                break;
            }
            data.topSuppliers.add(
                bestName +
                ' — ' +
                supplierCount.get(bestName) +
                ' nota(s) — R$ ' +
                String.valueOf(bestAmount.setScale(2)).replace('.', ',')
            );
            remaining.remove(bestName);
        }
        return data;
    }
}
