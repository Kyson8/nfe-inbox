public with sharing class NfeXmlParser {
    public class NfeXmlException extends Exception {}

    public class ParsedItem {
        public String productCode;
        public String description;
        public String ncm;
        public String cfop;
        public String unit;
        public Decimal quantity;
        public Decimal unitPrice;
        public Decimal lineTotal;
    }

    public class ParsedInvoice {
        public String accessKey;
        public String invoiceNumber;
        public String series;
        public Date issueDate;
        public String supplierCnpj;
        public String supplierName;
        public Decimal totalAmount;
        public Decimal productsTotal;
        public List<ParsedItem> items = new List<ParsedItem>();
    }

    public static ParsedInvoice parse(String xmlContent) {
        if (String.isBlank(xmlContent)) {
            throw new NfeXmlException('Arquivo XML vazio.');
        }

        Dom.Document doc = new Dom.Document();
        try {
            doc.load(xmlContent);
        } catch (Exception e) {
            throw new NfeXmlException('XML inválido: não foi possível ler o arquivo.');
        }

        Dom.XmlNode root = doc.getRootElement();
        String rootName = localName(root);
        Dom.XmlNode nfeNode;
        if (rootName == 'nfeProc') {
            nfeNode = child(root, 'NFe');
        } else if (rootName == 'NFe') {
            nfeNode = root;
        } else {
            throw new NfeXmlException('XML não é uma NF-e (esperado nfeProc ou NFe).');
        }
        if (nfeNode == null) {
            throw new NfeXmlException('XML não contém o elemento NFe.');
        }

        Dom.XmlNode infNFe = child(nfeNode, 'infNFe');
        if (infNFe == null) {
            throw new NfeXmlException('XML não contém o grupo infNFe.');
        }

        ParsedInvoice inv = new ParsedInvoice();
        String rawId = infNFe.getAttribute('Id', null);
        if (String.isNotBlank(rawId) && rawId.startsWith('NFe')) {
            rawId = rawId.substring(3);
        }
        inv.accessKey = rawId == null ? '' : rawId.trim();
        if (!isFortyFourDigits(inv.accessKey)) {
            throw new NfeXmlException('Chave de acesso ausente ou inválida: esperados 44 dígitos.');
        }
        if (!hasValidCheckDigit(inv.accessKey)) {
            throw new NfeXmlException('Dígito verificador da chave de acesso inválido.');
        }

        String protocolKey = protocolAccessKey(root);
        if (String.isNotBlank(protocolKey) && protocolKey != inv.accessKey) {
            throw new NfeXmlException('A chave do protocolo não confere com a chave da NF-e.');
        }
        Dom.XmlNode protNFe = child(root, 'protNFe');
        if (protNFe != null) {
            Dom.XmlNode infProt = child(protNFe, 'infProt');
            String cStat = text(child(infProt, 'cStat'));
            if (cStat != '100') {
                throw new NfeXmlException(
                    'NF-e não autorizada pela SEFAZ' +
                    (String.isBlank(cStat) ? '.' : ' (cStat ' + cStat + ').')
                );
            }
        }

        Dom.XmlNode ide = child(infNFe, 'ide');
        if (ide == null) {
            throw new NfeXmlException('XML não contém o grupo ide.');
        }
        if (text(child(ide, 'mod')) != '55') {
            throw new NfeXmlException('Somente NF-e modelo 55 é aceita.');
        }

        inv.invoiceNumber = text(child(ide, 'nNF'));
        inv.series = text(child(ide, 'serie'));
        inv.issueDate = parseDate(text(child(ide, 'dhEmi')));

        Dom.XmlNode emit = child(infNFe, 'emit');
        if (emit == null) {
            throw new NfeXmlException('XML não contém o emitente.');
        }
        inv.supplierCnpj = onlyDigits(text(child(emit, 'CNPJ')));
        inv.supplierName = text(child(emit, 'xNome'));
        if (inv.supplierCnpj.length() != 14) {
            throw new NfeXmlException('O emitente da NF-e não tem um CNPJ válido.');
        }
        if (String.isBlank(inv.supplierName)) {
            throw new NfeXmlException('O emitente da NF-e não tem razão social.');
        }

        Dom.XmlNode dest = child(infNFe, 'dest');
        if (dest == null) {
            throw new NfeXmlException('A NF-e não tem destinatário.');
        }
        String destinationCnpj = onlyDigits(text(child(dest, 'CNPJ')));
        if (destinationCnpj.length() != 14) {
            throw new NfeXmlException('O destinatário da NF-e não tem um CNPJ válido.');
        }
        NfeInboxSettings__mdt settings = NfeInboxSettings__mdt.getInstance('Default');
        String companyCnpj = settings == null
            ? ''
            : onlyDigits(settings.CompanyCNPJ__c);
        if (companyCnpj.length() != 14) {
            throw new NfeXmlException(
                'Configure o CNPJ da empresa em NfeInboxSettings.Default antes de importar NF-e.'
            );
        }
        if (destinationCnpj != companyCnpj) {
            throw new NfeXmlException(
                'A NF-e foi emitida para outro destinatário (CNPJ ' + destinationCnpj + ').'
            );
        }

        Dom.XmlNode total = child(infNFe, 'total');
        Dom.XmlNode icmsTotal = child(total, 'ICMSTot');
        inv.totalAmount = parseDecimal(text(child(icmsTotal, 'vNF')), 'valor total (vNF)');
        inv.productsTotal = parseDecimal(
            text(child(icmsTotal, 'vProd')),
            'valor dos produtos (vProd)'
        );

        for (Dom.XmlNode det : infNFe.getChildElements()) {
            if (localName(det) != 'det') {
                continue;
            }
            Dom.XmlNode prod = child(det, 'prod');
            if (prod == null) {
                continue;
            }
            ParsedItem item = new ParsedItem();
            item.productCode = text(child(prod, 'cProd'));
            item.description = text(child(prod, 'xProd'));
            item.ncm = text(child(prod, 'NCM'));
            item.cfop = text(child(prod, 'CFOP'));
            item.unit = text(child(prod, 'uCom'));
            item.quantity = parseDecimal(text(child(prod, 'qCom')), 'quantidade do item');
            item.unitPrice = parseDecimal(text(child(prod, 'vUnCom')), 'valor unitário do item');
            item.lineTotal = parseDecimal(text(child(prod, 'vProd')), 'valor total do item');
            if (String.isBlank(item.description)) {
                throw new NfeXmlException('Há um item sem descrição na NF-e.');
            }
            inv.items.add(item);
        }

        if (inv.items.isEmpty()) {
            throw new NfeXmlException('A NF-e não tem itens.');
        }
        return inv;
    }

    private static String protocolAccessKey(Dom.XmlNode root) {
        Dom.XmlNode protNFe = child(root, 'protNFe');
        Dom.XmlNode infProt = child(protNFe, 'infProt');
        Dom.XmlNode chNFe = child(infProt, 'chNFe');
        String key = text(chNFe);
        return key == null ? null : onlyDigits(key);
    }

    private static Boolean isFortyFourDigits(String value) {
        if (String.isBlank(value) || value.length() != 44) {
            return false;
        }
        return value.isNumeric();
    }

    private static Boolean hasValidCheckDigit(String key) {
        Integer total = 0;
        Integer weight = 2;
        for (Integer i = key.length() - 2; i >= 0; i--) {
            total += (key.charAt(i) - 48) * weight;
            weight++;
            if (weight > 9) {
                weight = 2;
            }
        }
        Integer dv = 11 - Math.mod(total, 11);
        if (dv >= 10) {
            dv = 0;
        }
        return key.substring(43, 44) == String.valueOf(dv);
    }

    private static Date parseDate(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        try {
            return Date.valueOf(value.substring(0, 10));
        } catch (Exception e) {
            throw new NfeXmlException('Data de emissão inválida.');
        }
    }

    private static Decimal parseDecimal(String value, String label) {
        if (String.isBlank(value)) {
            throw new NfeXmlException('Campo obrigatório ausente: ' + label + '.');
        }
        try {
            return Decimal.valueOf(value.trim());
        } catch (Exception e) {
            throw new NfeXmlException('Valor numérico inválido em ' + label + '.');
        }
    }

    private static String onlyDigits(String value) {
        if (value == null) {
            return '';
        }
        return value.replaceAll('[^0-9]', '');
    }

    private static String text(Dom.XmlNode node) {
        if (node == null) {
            return null;
        }
        String value = node.getText();
        return value == null ? null : value.trim();
    }

    private static String localName(Dom.XmlNode node) {
        if (node == null) {
            return '';
        }
        String name = node.getName();
        if (String.isBlank(name)) {
            return '';
        }
        Integer colon = name.indexOf(':');
        return colon >= 0 ? name.substring(colon + 1) : name;
    }

    private static Dom.XmlNode child(Dom.XmlNode parent, String name) {
        if (parent == null) {
            return null;
        }
        for (Dom.XmlNode candidate : parent.getChildElements()) {
            if (localName(candidate) == name) {
                return candidate;
            }
        }
        return null;
    }
}
