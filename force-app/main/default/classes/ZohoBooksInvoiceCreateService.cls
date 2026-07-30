/**
 * Creates an invoice in Zoho Books from Salesforce data.
 * Called by InvoiceZohoSyncController after a customer_id has been resolved.
 */
public with sharing class ZohoBooksInvoiceCreateService {

    public class ZohoInvoiceCreateException extends Exception {}

    public class LineItemInput {
        public String name;
        public Decimal rate;
        public Decimal quantity;
    }

    public static ZohoInvoiceWrapper createInvoice(String customerId, Date invoiceDate, Date dueDate, List<LineItemInput> lineItems) {
        if (String.isBlank(customerId)) {
            throw new ZohoInvoiceCreateException('customerId is required.');
        }
        if (lineItems == null || lineItems.isEmpty()) {
            throw new ZohoInvoiceCreateException('At least one line item is required to create a Zoho Books invoice.');
        }

        List<Object> zohoLineItems = new List<Object>();
        for (LineItemInput li : lineItems) {
            zohoLineItems.add(new Map<String, Object>{
                'name' => li.name,
                'rate' => li.rate,
                'quantity' => li.quantity
            });
        }

        Map<String, Object> payload = new Map<String, Object>{
            'customer_id' => customerId,
            'date' => formatDate(invoiceDate != null ? invoiceDate : Date.today()),
            'line_items' => zohoLineItems
        };
        if (dueDate != null) {
            payload.put('due_date', formatDate(dueDate));
        }

        HttpRequest req = new HttpRequest();
        req.setEndpoint(ZohoBooksApiService.NAMED_CREDENTIAL + '/books/v3/invoices'
            + '?organization_id=' + EncodingUtil.urlEncode(ZohoBooksConfigSelector.getOrganizationId(), 'UTF-8'));
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(payload));
        req.setTimeout(60000);

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200 && res.getStatusCode() != 201) {
            throw new ZohoInvoiceCreateException('Zoho Books invoice creation failed (HTTP ' + res.getStatusCode() + '): ' + res.getBody());
        }

        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        return ZohoInvoiceWrapper.fromMap((Map<String, Object>) body.get('invoice'));
    }

    private static String formatDate(Date d) {
        return String.valueOf(d.year()) + '-' + pad(d.month()) + '-' + pad(d.day());
    }

    private static String pad(Integer i) {
        return i < 10 ? '0' + i : String.valueOf(i);
    }
}