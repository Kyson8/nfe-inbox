@IsTest
public class NfeXmlTestData {
    public static String companyCnpj() {
        NfeInboxSettings__mdt settings = NfeInboxSettings__mdt.getInstance('Default');
        return settings == null
            ? ''
            : settings.CompanyCNPJ__c.replaceAll('[^0-9]', '');
    }

    public static String buildXml(
        String key,
        String nfeNumber,
        String item2Value,
        String productsTotal,
        String totalNf,
        String protocolKey
    ) {
        String xml =
            '<?xml version="1.0" encoding="UTF-8"?>' +
            '<nfeProc xmlns="http://www.portalfiscal.inf.br/nfe" versao="4.00">' +
            '<NFe><infNFe Id="NFe' +
            key +
            '" versao="4.00">' +
            '<ide><mod>55</mod><nNF>' +
            nfeNumber +
            '</nNF><serie>1</serie>' +
            '<dhEmi>2026-12-17T10:00:00-03:00</dhEmi></ide>' +
            '<emit><CNPJ>12345678000195</CNPJ><xNome>Fornecedor Exemplo Ltda</xNome></emit>' +
            '<dest><CNPJ>' +
            companyCnpj() +
            '</CNPJ></dest>' +
            '<det nItem="1"><prod><cProd>SKU-001</cProd><xProd>Papel A4</xProd>' +
            '<NCM>48025590</NCM><CFOP>5102</CFOP><uCom>UN</uCom><qCom>2.0000</qCom>' +
            '<vUnCom>25.00</vUnCom><vProd>50.00</vProd></prod></det>' +
            '<det nItem="2"><prod><cProd>SKU-002</cProd><xProd>Caneta Azul</xProd>' +
            '<NCM>96081000</NCM><CFOP>5102</CFOP><uCom>UN</uCom><qCom>10.0000</qCom>' +
            '<vUnCom>1.00</vUnCom><vProd>' +
            item2Value +
            '</vProd></prod></det>' +
            '<total><ICMSTot><vProd>' +
            productsTotal +
            '</vProd><vNF>' +
            totalNf +
            '</vNF></ICMSTot></total>' +
            '</infNFe></NFe>';
        if (String.isNotBlank(protocolKey)) {
            xml +=
                '<protNFe versao="4.00"><infProt><chNFe>' +
                protocolKey +
                '</chNFe><cStat>100</cStat></infProt></protNFe>';
        }
        return xml + '</nfeProc>';
    }
}
