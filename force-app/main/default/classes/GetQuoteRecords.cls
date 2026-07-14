/**
 * Author      : Bhargav
 * Description : Backend controller for Quote PDF generation.
 * Retrieves quote details and related quote line items, and saves
 * generated PDF documents against the corresponding Quote record.
 */
public with sharing class GetQuoteRecords {
    @AuraEnabled(Cacheable=true)
    public static List<Quote> getQuotes(Id recordQuoteId){
        return [SELECT Id, Name, TotalPrice, QuoteNumber, CreatedDate,
                    (SELECT Id, Product2.Name, Description, UnitPrice, Quantity, TotalPrice 
                     FROM QuoteLineItems ORDER BY SortOrder) 
                FROM Quote WHERE Id = :recordQuoteId];
    }
    
    @AuraEnabled(Cacheable=false)
    public static void savePdfToQuote(String quoteId, String content){
        try {   
            Blob pdfContent = EncodingUtil.base64Decode(content);
            
            // Standard Salesforce Document setup
            QuoteDocument qd = new QuoteDocument();
            qd.QuoteId = quoteId;
            qd.Document = pdfContent;
            insert qd;
        } catch (Exception e) {
            throw new AuraHandledException('Error saving Quote Document: ' + e.getMessage());
        }
    }
}