/**
 * Author      : Bhargav
 * Description : Visualforce PDF controller for Quote generation.
 * Retrieves Quote details, related Quote Line Items, and calculates
 * subtotal, tax, and grand total values for rendering the Quote PDF document.
 */
public with sharing class QuotePdfController {

    public Quote quote {get; private set;}
    public List<QuoteLineItem> lineItems {get; private set;}

    public Decimal subtotal {get; private set;}
    public Decimal tax {get; private set;}
    public Decimal grandTotal {get; private set;}

    public QuotePdfController() {

        Id quoteId = ApexPages.currentPage().getParameters().get('id');

        if(quoteId == null){
            return;
        }

        quote = [
            SELECT
                Id,
                Name,
                QuoteNumber,
                Status,
                CreatedDate,
                ExpirationDate,
                TotalPrice,
                Tax,
                Owner.Name,
                Owner.Email,
                Owner.Phone,
                Account.Name,
                Account.BillingStreet,
                Account.BillingCity,
                Account.BillingState,
                Account.BillingCountry,
                Account.BillingPostalCode,
                (
                    SELECT
                        Product2.Name,
                        Product2.Description,
                        Quantity,
                        UnitPrice,
                        TotalPrice
                    FROM QuoteLineItems
                    ORDER BY LineNumber
                )
            FROM Quote
            WHERE Id=:quoteId
        ];

        lineItems = quote.QuoteLineItems;

        subtotal = quote.TotalPrice;
        tax = quote.Tax;
        grandTotal = subtotal + tax;

    }

}