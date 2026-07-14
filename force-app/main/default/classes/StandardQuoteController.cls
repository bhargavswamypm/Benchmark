/**
 * Author      : Bhargav
 * Description : Backend controller for Quote management.
 * Retrieves quote details and line items, generates and stores quote PDFs,
 * fetches the latest quote attachment, and sends quote documents to customers via email.
 */
public with sharing class StandardQuoteController {
    
    @AuraEnabled(Cacheable=true)
    public static List<Quote> getQuoteDetails(Id quoteId) {
        List<Quote> quoteList = [
            SELECT 
                Id,
                Name,
                QuoteNumber,
                TotalPrice,
                Tax,
                Discount,
                ExpirationDate,
                Status,
                Email,
                Phone,
                BillingStreet,
                BillingCity,
                BillingState,
                BillingCountry,
                BillingPostalCode,
                ShippingStreet,
                ShippingCity,
                ShippingState,
                ShippingCountry,
                ShippingPostalCode,
                Description,
                CreatedDate,
                LastModifiedDate,
                Owner.Name,
                Owner.Email,
                Owner.Phone,
                Account.Name,
                Account.BillingStreet,
                Account.BillingCity,
                Account.BillingState,
                Account.BillingCountry,
                Account.BillingPostalCode,
                Account.ShippingStreet,
                Account.ShippingCity,
                Account.ShippingState,
                Account.ShippingCountry,
                Account.ShippingPostalCode,
                (
                    SELECT 
                        Id,
                        LineNumber,
                        Product2.Name,
                        Product2.Description,
                        Description,
                        Quantity,
                        Display_name__c,
                        cities_covered__c,
                        duration__c,
                        UnitPrice,
                        Subtotal,
                        TotalPrice
                    FROM QuoteLineItems 
                    ORDER BY LineNumber
                )
            FROM Quote 
            WHERE Id = :quoteId
        ];
        return quoteList;
    }

@AuraEnabled
public static void savePdfToQuote(String quoteId, String pdfContent) {

    System.debug('===== savePdfToQuote START =====');

    try {

        System.debug('Quote Id : ' + quoteId);

        System.debug('PDF Length : ' + pdfContent.length());

        Blob pdfBlob = EncodingUtil.base64Decode(pdfContent);

        System.debug('Blob Size : ' + pdfBlob.size());

        QuoteDocument quoteDocument = new QuoteDocument();
        quoteDocument.QuoteId = quoteId;
        quoteDocument.Document = pdfBlob;

        insert quoteDocument;

        System.debug('===== QuoteDocument Inserted =====');

    } catch (Exception e) {

        System.debug('===== ERROR =====');
        System.debug(e.getMessage());
        System.debug(e.getStackTraceString());

        throw new AuraHandledException(e.getMessage());
    }
}

@AuraEnabled
public static void sendQuoteEmail(
    Id quoteId,
    Id contentDocumentId
) {

    try {

            Quote quote = [
            SELECT Id, QuoteNumber,email
            FROM Quote
            WHERE Id = :quoteId
            LIMIT 1
        ];

        String recipientEmail = quote.Email;

        if (String.isBlank(recipientEmail)) {
            throw new AuraHandledException('Recipient email cannot be empty.');
        }

        ContentVersion version = [
            SELECT
                Title,
                VersionData
            FROM ContentVersion
            WHERE ContentDocumentId = :contentDocumentId
            AND IsLatest = true
            LIMIT 1
        ];

        Messaging.EmailFileAttachment attachment =
            new Messaging.EmailFileAttachment();

        attachment.setFileName(version.Title + '.pdf');
        attachment.setBody(version.VersionData);

        Messaging.SingleEmailMessage email =
            new Messaging.SingleEmailMessage();

        email.setToAddresses(new List<String>{ recipientEmail });
        email.setSubject('Quote : ' + quote.QuoteNumber);
        email.setPlainTextBody(
            'Dear Customer,\n\n' +
            'Please find the attached Quote.\n\n' +
            'Regards'
        );

        email.setFileAttachments(
            new Messaging.EmailFileAttachment[] { attachment }
        );

        Messaging.SendEmailResult[] result =
            Messaging.sendEmail(
                new Messaging.SingleEmailMessage[] { email }
            );

        if (!result[0].isSuccess()) {
            throw new AuraHandledException(
                result[0].getErrors()[0].getMessage()
            );
        }

    } catch (Exception ex) {
        throw new AuraHandledException(ex.getMessage());
    }
}

@AuraEnabled(cacheable=true)
public static Map<String, String> getLatestQuoteAttachment(Id quoteId) {

    List<ContentDocumentLink> links = [
        SELECT
            ContentDocumentId,
            ContentDocument.Title,
            ContentDocument.CreatedDate,
            ContentDocument.FileType,
            ContentDocument.LatestPublishedVersionId
        FROM ContentDocumentLink
        WHERE LinkedEntityId = :quoteId
        ORDER BY ContentDocument.CreatedDate DESC
        LIMIT 1
    ];

    Quote q = [
    SELECT Email
    FROM Quote
    WHERE Id = :quoteId
];

    if (links.isEmpty()) {
        return null;
    }

    ContentDocumentLink link = links[0];

return new Map<String, String>{
    'documentId'  => link.ContentDocumentId,
    'versionId'   => link.ContentDocument.LatestPublishedVersionId,
    'title'       => link.ContentDocument.Title,
    'createdDate' => link.ContentDocument.CreatedDate.format(),
    'fileType'    => link.ContentDocument.FileType,
    'email'       => q.Email
};
}
}