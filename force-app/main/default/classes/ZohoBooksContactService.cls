/**
 * Finds an existing Zoho Books contact (customer) by email, or creates one.
 * Zoho invoices are always attached to a contact_id, so this runs before
 * invoice creation whenever Invoice__c.Zoho_Customer_Id__c isn't already set.
 */
public with sharing class ZohoBooksContactService {

    public class ZohoContactException extends Exception {}

    public static String findOrCreateContactId(String contactName, String email) {
        if (String.isBlank(contactName)) {
            throw new ZohoContactException('A contact/company name is required to find or create a Zoho Books customer.');
        }

        String existingId = String.isNotBlank(email) ? findContactIdByEmail(email) : null;
        if (String.isNotBlank(existingId)) {
            return existingId;
        }

        return createContact(contactName, email);
    }

    private static String findContactIdByEmail(String email) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(ZohoBooksApiService.NAMED_CREDENTIAL + '/books/v3/contacts'
            + '?organization_id=' + EncodingUtil.urlEncode(ZohoBooksConfigSelector.getOrganizationId(), 'UTF-8')
            + '&email=' + EncodingUtil.urlEncode(email, 'UTF-8'));
        req.setMethod('GET');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(60000);

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200) {
            throw new ZohoContactException('Zoho Books contact search failed (HTTP ' + res.getStatusCode() + '): ' + res.getBody());
        }

        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        List<Object> contacts = (List<Object>) body.get('contacts');
        if (contacts != null && !contacts.isEmpty()) {
            return (String) ((Map<String, Object>) contacts[0]).get('contact_id');
        }
        return null;
    }

    private static String createContact(String contactName, String email) {
        Map<String, Object> payload = new Map<String, Object>{ 'contact_name' => contactName };

        if (String.isNotBlank(email)) {
            payload.put('contact_persons', new List<Object>{
                new Map<String, Object>{ 'email' => email, 'is_primary_contact' => true }
            });
        }

        HttpRequest req = new HttpRequest();
        req.setEndpoint(ZohoBooksApiService.NAMED_CREDENTIAL + '/books/v3/contacts'
            + '?organization_id=' + EncodingUtil.urlEncode(ZohoBooksConfigSelector.getOrganizationId(), 'UTF-8'));
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(payload));
        req.setTimeout(60000);

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200 && res.getStatusCode() != 201) {
            throw new ZohoContactException('Zoho Books contact creation failed (HTTP ' + res.getStatusCode() + '): ' + res.getBody());
        }

        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        Map<String, Object> contact = (Map<String, Object>) body.get('contact');
        return (String) contact.get('contact_id');
    }
}