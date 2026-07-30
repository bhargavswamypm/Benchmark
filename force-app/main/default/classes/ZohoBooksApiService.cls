/**
 * Thin callout wrapper around the Zoho Books "Get an Invoice" endpoint.
 *
 * Auth: relies on a Named Credential ("Zoho_Books") backed by an External
 * Credential using an OAuth 2.0 Auth Provider for Zoho. Salesforce handles
 * token acquisition/refresh automatically once that's configured — no
 * refresh-token or client-secret handling lives in Apex. See README.md
 * for the one-time setup steps.
 */
public with sharing class ZohoBooksApiService {

    public static final String NAMED_CREDENTIAL = 'callout:Zoho_Books';

    public class ZohoApiException extends Exception {}

    public static ZohoInvoiceWrapper getInvoice(String zohoInvoiceId) {
        if (String.isBlank(zohoInvoiceId)) {
            throw new ZohoApiException('zohoInvoiceId is required.');
        }

        String organizationId = ZohoBooksConfigSelector.getOrganizationId();

        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + '/books/v3/invoices/' + EncodingUtil.urlEncode(zohoInvoiceId, 'UTF-8')
            + '?organization_id=' + EncodingUtil.urlEncode(organizationId, 'UTF-8'));
        req.setMethod('GET');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(60000);

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() == 200) {
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            return ZohoInvoiceWrapper.fromMap((Map<String, Object>) body.get('invoice'));
        }

        if (res.getStatusCode() == 404) {
            throw new ZohoApiException('Invoice ' + zohoInvoiceId + ' was not found in Zoho Books (404).');
        }

        throw new ZohoApiException('Zoho Books API error (HTTP ' + res.getStatusCode() + '): ' + res.getBody());
    }
}