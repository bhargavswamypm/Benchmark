/**
 * Creates a Sales Order in Zoho Books. Mirrors ZohoBooksInvoiceCreateService's
 * shape (Zoho's salesorder and invoice payloads are nearly identical) but
 * targets a different endpoint, since a Sales Order is a distinct Zoho Books
 * document type from an Invoice.
 *
 * NOTE: Sales Orders must be enabled as a module in the target Zoho Books
 * organization (Settings > Preferences > Sales Orders). If it's off, this
 * call fails with a Zoho error indicating the feature isn't available.
 */
public with sharing class ZohoBooksSalesOrderCreateService {

    public class ZohoSalesOrderException extends Exception {}

    public class LineItemInput {
        public String name;
        public Decimal rate;
        public Decimal quantity;
    }

    public static ZohoInvoiceWrapper createSalesOrder(String customerId, Date orderDate,String opportunityName, List<LineItemInput> lineItems) {
        if (String.isBlank(customerId)) {
            throw new ZohoSalesOrderException('customerId is required.');
        }
        if (lineItems == null || lineItems.isEmpty()) {
            throw new ZohoSalesOrderException('At least one line item is required to create a Zoho Books sales order.');
        }

        List<Object> zohoLineItems = new List<Object>();
        for (LineItemInput li : lineItems) {
            zohoLineItems.add(new Map<String, Object>{
                'name' => li.name,
                'rate' => li.rate,
                'quantity' => li.quantity
            });
        }

List<Object> customFields = new List<Object>{
    new Map<String, Object>{
        'customfield_id' => '857304000000103010',
        'value' => opportunityName
    }
};

Map<String, Object> payload = new Map<String, Object>{
    'customer_id' => customerId,
    'date' => formatDate(orderDate != null ? orderDate : Date.today()),
    'line_items' => zohoLineItems,
    'custom_fields' => customFields
};

        HttpRequest req = new HttpRequest();
        req.setEndpoint(ZohoBooksApiService.NAMED_CREDENTIAL + '/books/v3/salesorders'
            + '?organization_id=' + EncodingUtil.urlEncode(ZohoBooksConfigSelector.getOrganizationId(), 'UTF-8'));
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(payload));
        req.setTimeout(60000);

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200 && res.getStatusCode() != 201) {
            throw new ZohoSalesOrderException('Zoho Books sales order creation failed (HTTP ' + res.getStatusCode() + '): ' + res.getBody());
        }

        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        // Zoho's response root key for this endpoint is "salesorder" (not "invoice"),
        // but the shape (invoice_id/invoice_number-equivalent fields) lines up closely
        // enough that reusing ZohoInvoiceWrapper's parser via a remapped key works.
        Map<String, Object> soMap = (Map<String, Object>) body.get('salesorder');
        return wrapSalesOrder(soMap);
    }

    private static ZohoInvoiceWrapper wrapSalesOrder(Map<String, Object> soMap) {
        ZohoInvoiceWrapper w = new ZohoInvoiceWrapper();
        if (soMap == null) {
            return w;
        }
        w.invoiceId = (String) soMap.get('salesorder_id');
        w.invoiceNumber = (String) soMap.get('salesorder_number');
        w.status = (String) soMap.get('status');
        w.total = toDecimal(soMap.get('total'));
        w.balance = 0;
        w.amountPaid = 0;
        return w;
    }

    private static Decimal toDecimal(Object val) {
        if (val == null) {
            return 0;
        }
        return Decimal.valueOf(String.valueOf(val));
    }

    private static String formatDate(Date d) {
        return String.valueOf(d.year()) + '-' + pad(d.month()) + '-' + pad(d.day());
    }

    private static String pad(Integer i) {
        return i < 10 ? '0' + i : String.valueOf(i);
    }
}