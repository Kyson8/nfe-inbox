public with sharing class NfeInboxEmailHandler implements Messaging.InboundEmailHandler {
    public Messaging.InboundEmailResult handleInboundEmail(
        Messaging.InboundEmail email,
        Messaging.InboundEnvelope envelope
    ) {
        Messaging.InboundEmailResult result = new Messaging.InboundEmailResult();
        if (email == null || email.binaryAttachments == null || email.binaryAttachments.isEmpty()) {
            result.success = false;
            result.message = 'Nenhum anexo XML encontrado.';
            return result;
        }

        Integer imported = 0;
        Integer duplicate = 0;
        List<String> errors = new List<String>();
        for (Messaging.InboundEmail.BinaryAttachment attachment : email.binaryAttachments) {
            String name = attachment.fileName == null ? 'nf-e.xml' : attachment.fileName;
            if (!name.toLowerCase().endsWith('.xml')) {
                continue;
            }
            Savepoint checkpoint = Database.setSavepoint();
            try {
                NfeImportResult importResult = NfeInvoiceService.importXml(
                    attachment.body.toString(),
                    name
                );
                if (importResult.duplicate) {
                    duplicate++;
                } else {
                    imported++;
                }
            } catch (Exception e) {
                Database.rollback(checkpoint);
                errors.add(name + ': ' + e.getMessage());
            }
        }

        if (imported == 0 && duplicate == 0 && errors.isEmpty()) {
            result.success = false;
            result.message = 'Nenhum anexo XML encontrado.';
        } else {
            result.success = errors.isEmpty();
            result.message =
                imported +
                ' importada(s), ' +
                duplicate +
                ' já importada(s), ' +
                errors.size() +
                ' erro(s).' +
                (errors.isEmpty() ? '' : ' ' + String.join(errors, ' | '));
        }
        return result;
    }
}
