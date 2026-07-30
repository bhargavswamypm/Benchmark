/**
 * Purpose: Powers the "Add Contact" and "Existing Contact" buttons on the
 * Related Contacts (opportunityDocumentVerification) LWC.
 *
 * - getAvailableAccountContacts: contacts that already exist on this
 *   Opportunity's Account but do NOT yet have an OpportunityContactRole on
 *   THIS specific Opportunity. Used to populate the "Existing Contact" modal.
 * - createAndLinkContact: creates a brand new Contact (blocking duplicates
 *   by Email/Phone on the same Account) and links it to this Opportunity
 *   via OpportunityContactRole.
 * - linkExistingContacts: links one or more already-existing Account
 *   Contacts to this Opportunity via OpportunityContactRole.
 * - createAndLinkContacts: multi-row version used by the "Add Contact"
 *   modal table. On a duplicate Email/Phone it throws a structured
 *   "DUPLICATE_CONTACT_JSON:{...}" error (row indexes, 0-based, matching
 *   the order of the rows the client submitted) so the LWC can flag the
 *   exact offending row/field instead of just showing a count.
 *
 * Inserting the OpportunityContactRole is what the existing Applicant
 * Checklist generation Flow is triggered off of - once the role is
 * inserted, the Flow reads the Opportunity's Products / Checklist Master
 * config and generates that contact's Applicant_Checklist__c rows.
 */
public with sharing class OpportunityContactManagerController {

    @AuraEnabled(cacheable=true)
    public static List<AvailableContactWrapper> getAvailableAccountContacts(Id opportunityId) {

        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity Id is required.');
        }

        List<Opportunity> opps = [
            SELECT AccountId
            FROM Opportunity
            WHERE Id = :opportunityId
        ];

        List<AvailableContactWrapper> results = new List<AvailableContactWrapper>();

        if (opps.isEmpty() || opps[0].AccountId == null) {
            return results;
        }

        Id accountId = opps[0].AccountId;

        Set<Id> alreadyLinkedContactIds = new Set<Id>();

        for (OpportunityContactRole ocr : [
            SELECT ContactId
            FROM OpportunityContactRole
            WHERE OpportunityId = :opportunityId
            AND ContactId != null
        ]) {
            alreadyLinkedContactIds.add(ocr.ContactId);
        }

        for (Contact con : [
            SELECT Id, Name, Email, Phone
            FROM Contact
            WHERE AccountId = :accountId
            AND Id NOT IN :alreadyLinkedContactIds
            ORDER BY Name
        ]) {

            AvailableContactWrapper wrapper = new AvailableContactWrapper();
            wrapper.contactId = con.Id;
            wrapper.contactName = con.Name;
            wrapper.email = con.Email;
            wrapper.phone = con.Phone;

            results.add(wrapper);

        }

        return results;

    }

    @AuraEnabled
    public static Id createAndLinkContact(Id opportunityId, String fullName, String email, String phone) {

        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity Id is required.');
        }

        if (String.isBlank(fullName) || String.isBlank(email) || String.isBlank(phone)) {
            throw new AuraHandledException('Name, Email and Phone are all required.');
        }

        List<Opportunity> opps = [
            SELECT AccountId
            FROM Opportunity
            WHERE Id = :opportunityId
        ];

        if (opps.isEmpty() || opps[0].AccountId == null) {
            throw new AuraHandledException('This Opportunity has no Account - cannot add a Contact.');
        }

        Id accountId = opps[0].AccountId;

        String trimmedEmail = email.trim();
        String trimmedPhone = phone.trim();

        // Block duplicates: same Email OR same Phone anywhere in the org.
        List<Contact> duplicates = [
            SELECT Id, Name, Email, Phone
            FROM Contact
            WHERE Email = :trimmedEmail
            OR Phone = :trimmedPhone
        ];

        if (!duplicates.isEmpty()) {

            List<String> duplicateInfo = new List<String>();

            for (Contact con : duplicates) {

                duplicateInfo.add(
                    con.Name +
                    ' (' +
                    (con.Email != null ? con.Email : '') +
                    ' / ' +
                    (con.Phone != null ? con.Phone : '') +
                    ')'
                );
            }

            throw new AuraHandledException(
                'Duplicate contacts found: ' +
                String.join(duplicateInfo, ', ')
            );
        }

        // Single "Name" input from the modal - split into First/Last for the
        // standard Contact fields. Last word = LastName, everything before
        // it = FirstName.
        List<String> nameParts = fullName.trim().split(' ');
        String lastName = nameParts.remove(nameParts.size() - 1);
        String firstName = nameParts.isEmpty() ? null : String.join(nameParts, ' ');

        Contact newContact = new Contact();
        newContact.AccountId = accountId;
        newContact.FirstName = firstName;
        newContact.LastName = lastName;
        newContact.Email = trimmedEmail;
        newContact.Phone = trimmedPhone;

        insert newContact;

        OpportunityContactRole ocr = new OpportunityContactRole();
        ocr.OpportunityId = opportunityId;
        ocr.ContactId = newContact.Id;
        ocr.IsPrimary = false;

        insert ocr;

        return newContact.Id;

    }

    @AuraEnabled
    public static void linkExistingContacts(Id opportunityId, List<Id> contactIds) {

        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity Id is required.');
        }

        if (contactIds == null || contactIds.isEmpty()) {
            throw new AuraHandledException('Select at least one contact to add.');
        }

        Set<Id> alreadyLinked = new Set<Id>();

        for (OpportunityContactRole ocr : [
            SELECT ContactId
            FROM OpportunityContactRole
            WHERE OpportunityId = :opportunityId
            AND ContactId IN :contactIds
        ]) {
            alreadyLinked.add(ocr.ContactId);
        }

        List<OpportunityContactRole> rolesToInsert = new List<OpportunityContactRole>();

        for (Id contactId : contactIds) {

            if (alreadyLinked.contains(contactId)) {
                continue;
            }

            OpportunityContactRole ocr = new OpportunityContactRole();
            ocr.OpportunityId = opportunityId;
            ocr.ContactId = contactId;
            ocr.IsPrimary = false;

            rolesToInsert.add(ocr);

        }

        if (!rolesToInsert.isEmpty()) {
            insert rolesToInsert;
        }

    }

    @AuraEnabled
    public static List<Id> createAndLinkContacts(Id opportunityId, String contactsJson) {

        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity Id is required.');
        }

        if (String.isBlank(contactsJson)) {
            throw new AuraHandledException('Add at least one contact row.');
        }

        List<ContactInput> contacts;

        try {
            contacts = (List<ContactInput>) JSON.deserialize(contactsJson, List<ContactInput>.class);
        } catch (Exception e) {
            throw new AuraHandledException('Could not read contact data sent from the form: ' + e.getMessage());
        }

        if (contacts == null || contacts.isEmpty()) {
            throw new AuraHandledException('Add at least one contact row.');
        }

        List<Opportunity> opps = [
            SELECT AccountId
            FROM Opportunity
            WHERE Id = :opportunityId
        ];

        if (opps.isEmpty() || opps[0].AccountId == null) {
            throw new AuraHandledException('This Opportunity has no Account - cannot add Contacts.');
        }

        Id accountId = opps[0].AccountId;

        // Validate required fields and normalize Email/Phone per row. The
        // row index here (0-based) is what gets sent back to the client on
        // a duplicate error, so it MUST line up with the order the rows
        // were submitted in.
        List<String> emailKeys = new List<String>();  // lowercased, trimmed
        List<String> phoneKeys = new List<String>();  // trimmed

        for (Integer i = 0; i < contacts.size(); i++) {

            ContactInput input = contacts[i];

            if (String.isBlank(input.fullName) || String.isBlank(input.email) || String.isBlank(input.phone)) {
                throw new AuraHandledException('Row ' + (i + 1) + ': Name, Email and Phone are all required.');
            }

            emailKeys.add(input.email.trim().toLowerCase());
            phoneKeys.add(input.phone.trim());

        }

        Set<Integer> emailDuplicateRows = new Set<Integer>();
        Set<Integer> phoneDuplicateRows = new Set<Integer>();

        // 1) Duplicates *within this submitted batch* - two rows sharing the
        // same Email or Phone as each other.
        Map<String, List<Integer>> rowsByEmail = new Map<String, List<Integer>>();
        Map<String, List<Integer>> rowsByPhone = new Map<String, List<Integer>>();

        for (Integer i = 0; i < contacts.size(); i++) {

            String emailKey = emailKeys[i];
            String phoneKey = phoneKeys[i];

            if (!rowsByEmail.containsKey(emailKey)) {
                rowsByEmail.put(emailKey, new List<Integer>());
            }
            rowsByEmail.get(emailKey).add(i);

            if (!rowsByPhone.containsKey(phoneKey)) {
                rowsByPhone.put(phoneKey, new List<Integer>());
            }
            rowsByPhone.get(phoneKey).add(i);

        }

        for (List<Integer> rowIndexes : rowsByEmail.values()) {
            if (rowIndexes.size() > 1) {
                emailDuplicateRows.addAll(rowIndexes);
            }
        }

        for (List<Integer> rowIndexes : rowsByPhone.values()) {
            if (rowIndexes.size() > 1) {
                phoneDuplicateRows.addAll(rowIndexes);
            }
        }

        // 2) Duplicates against Contacts that already exist in the org.
        Set<String> submittedEmails = new Set<String>();
        Set<String> submittedPhones = new Set<String>();

        for (ContactInput input : contacts) {
            submittedEmails.add(input.email.trim());
            submittedPhones.add(input.phone.trim());
        }

        Map<String, Boolean> existingEmailKeys = new Map<String, Boolean>();
        Map<String, Boolean> existingPhoneKeys = new Map<String, Boolean>();

        for (Contact con : [
            SELECT Id, Email, Phone
            FROM Contact
            WHERE Email IN :submittedEmails
            OR Phone IN :submittedPhones
        ]) {

            if (con.Email != null) {
                existingEmailKeys.put(con.Email.trim().toLowerCase(), true);
            }

            if (con.Phone != null) {
                existingPhoneKeys.put(con.Phone.trim(), true);
            }

        }

        for (Integer i = 0; i < contacts.size(); i++) {

            if (existingEmailKeys.containsKey(emailKeys[i])) {
                emailDuplicateRows.add(i);
            }

            if (existingPhoneKeys.containsKey(phoneKeys[i])) {
                phoneDuplicateRows.add(i);
            }

        }

        if (!emailDuplicateRows.isEmpty() || !phoneDuplicateRows.isEmpty()) {

            Map<String, Object> errorPayload = new Map<String, Object>{
                'emailDuplicateRows' => new List<Integer>(emailDuplicateRows),
                'phoneDuplicateRows' => new List<Integer>(phoneDuplicateRows),
                'emailCount' => emailDuplicateRows.size(),
                'phoneCount' => phoneDuplicateRows.size()
            };

            // Prefixed so the LWC can tell this apart from a plain-text
            // error and pull out exactly which rows/fields to flag.
            throw new AuraHandledException(
                'DUPLICATE_CONTACT_JSON:' + JSON.serialize(errorPayload)
            );

        }

        // No duplicates - build and insert the Contacts.
        List<Contact> contactsToInsert = new List<Contact>();

        for (ContactInput input : contacts) {

            List<String> nameParts = input.fullName.trim().split(' ');
            String lastName = nameParts.remove(nameParts.size() - 1);
            String firstName = nameParts.isEmpty() ? null : String.join(nameParts, ' ');

            Contact newContact = new Contact();
            newContact.AccountId = accountId;
            newContact.FirstName = firstName;
            newContact.LastName = lastName;
            newContact.Email = input.email.trim();
            newContact.Phone = input.phone.trim();

            contactsToInsert.add(newContact);

        }

        insert contactsToInsert;

        List<OpportunityContactRole> rolesToInsert = new List<OpportunityContactRole>();

        for (Contact con : contactsToInsert) {
            OpportunityContactRole ocr = new OpportunityContactRole();
            ocr.OpportunityId = opportunityId;
            ocr.ContactId = con.Id;
            ocr.IsPrimary = false;
            rolesToInsert.add(ocr);
        }

        insert rolesToInsert;

        List<Id> newContactIds = new List<Id>();

        for (Contact con : contactsToInsert) {
            newContactIds.add(con.Id);
        }

        return newContactIds;

    }

    // Wires up ApplicantChecklistGenerator (built by Bhargav) to this LWC.
    // Pulls every Contact currently linked to this Opportunity via
    // OpportunityContactRole and passes them all in, so contacts added
    // before products/checklist existed get backfilled too. Safe to call
    // repeatedly - ApplicantChecklistGenerator has its own dedup-key guard
    // so already-complete contacts are skipped, not duplicated.
    @AuraEnabled
    public static void generateChecklistForOpportunity(Id opportunityId) {

        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity Id is required.');
        }

        Set<Id> contactIds = new Set<Id>();

        for (OpportunityContactRole ocr : [
            SELECT ContactId
            FROM OpportunityContactRole
            WHERE OpportunityId = :opportunityId
            AND ContactId != null
        ]) {
            contactIds.add(ocr.ContactId);
        }

        if (contactIds.isEmpty()) {
            return;
        }

        ApplicantChecklistGenerator.Request req = new ApplicantChecklistGenerator.Request();
        req.opportunityId = opportunityId;
        req.contactIds = new List<Id>(contactIds);

        ApplicantChecklistGenerator.generate(
            new List<ApplicantChecklistGenerator.Request>{ req }
        );

    }

    public class ContactInput {
        @AuraEnabled public String fullName;
        @AuraEnabled public String email;
        @AuraEnabled public String phone;
    }

    public class AvailableContactWrapper {
        @AuraEnabled public Id contactId;
        @AuraEnabled public String contactName;
        @AuraEnabled public String email;
        @AuraEnabled public String phone;
    }

}