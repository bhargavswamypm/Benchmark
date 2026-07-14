/**
 * Author      : Bhargav
 * Description : Generates Quote PDF documents using a DOCX template.
 * Retrieves Quote details, merges data into a template, calls an external
 * conversion service, and returns the generated PDF file.
 */
public with sharing class QuoteDocxGenerator {
    
    @AuraEnabled
    public static Blob generateQuotePdf(Id quoteId) {
        try {
            // Step 1: Fetch Quote data
            Quote quote = [SELECT Id, QuoteNumber, BillingCity, BillingStreet, 
                                  BillingCountry, GrandTotal,
                                  (SELECT Quantity, UnitPrice, Description FROM QuoteLineItems)
                           FROM Quote WHERE Id = :quoteId];
            
            // Step 2: Get DOCX template from Static Resources
            StaticResource template = [SELECT Body FROM StaticResource 
                                       WHERE Name = 'FIT_Quote_Template'];
            
            // Step 3: Call Vercel function (your free microservice)
            Blob pdfBlob = callVercelFunction(template.Body, quote);
            
            return pdfBlob;
            
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Quote generation failed: ' + e.getMessage());
        }
    }
    
    private static Blob callVercelFunction(Blob docxTemplate, Quote quote) {
        HttpRequest req = new HttpRequest();
        
        // IMPORTANT: Replace with your actual Vercel deployment URL
        // You'll get this after deploying: https://your-project.vercel.app/api/convert-quote
        req.setEndpoint('https://fit-quote-converter.vercel.app/api/convert-quote');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(60000); // 60 seconds for conversion
        
        // Encode DOCX as base64 for JSON
        String docxBase64 = EncodingUtil.base64Encode(docxTemplate);
        
        // Build request body
        Map<String, Object> requestBody = new Map<String, Object>{
            'docx' => docxBase64,
            'quoteData' => new Map<String, Object>{
                'quoteNumber' => quote.QuoteNumber,
                'billingCity' => quote.BillingCity,
                'billingStreet' => quote.BillingStreet,
                'billingCountry' => quote.BillingCountry,
                'grandTotal' => quote.GrandTotal,
                'lineItems' => buildLineItemsList(quote.QuoteLineItems)
            }
        };
        
        req.setBody(JSON.serialize(requestBody));
        
        Http http = new Http();
        HttpResponse res = http.send(req);
        
        if (res.getStatusCode() == 200) {
            // Parse response and extract PDF
            Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            String pdfBase64 = (String) responseBody.get('pdf');
            
            if (pdfBase64 != null) {
                // Decode PDF from base64
                return EncodingUtil.base64Decode(pdfBase64);
            } else {
                throw new AuraHandledException('No PDF in response from Vercel');
            }
        } else {
            throw new AuraHandledException('Vercel error: ' + res.getStatus() + ' - ' + res.getBody());
        }
    }
    
    private static List<Map<String, Object>> buildLineItemsList(
        List<QuoteLineItem> items) {
        List<Map<String, Object>> result = new List<Map<String, Object>>();
        for (QuoteLineItem item : items) {
            result.add(new Map<String, Object>{
                'description' => item.Description,
                'quantity' => item.Quantity,
                'unitPrice' => item.UnitPrice,
                'total' => (item.Quantity * item.UnitPrice)
            });
        }
        return result;
    }
}