/**
 * Author: Bhargav
 * Purpose: Trigger handler class for Opportunity related automation.
 * Creates and manages portal access records when an Opportunity moves to
 * "Documents Requested" stage, generates secure upload URLs for contacts,
 * updates portal access expiry and status, and sends document request emails
 * to applicants.
 */
public class OpportunityTriggerHandler {

    public static void createPortalAccess(
        List<Opportunity> newList,
        Map<Id, Opportunity> oldMap
    ) {

        Set<Id> opportunityIds = new Set<Id>();
        Set<Id> accountIds = new Set<Id>();

        for (Opportunity opp : newList) {

            if (opp.StageName == 'Documents Requested' &&
                oldMap.get(opp.Id).StageName != 'Documents Requested') {

                opportunityIds.add(opp.Id);
                accountIds.add(opp.AccountId);
            }
        }

        if (opportunityIds.isEmpty()) {
            return;
        }

        Map<Id, List<Contact>> accountContacts = new Map<Id, List<Contact>>();

        for (Contact con : [
            SELECT Id,
                   AccountId,
                   Upload_URL__c
            FROM Contact
            WHERE AccountId IN :accountIds
        ]) {

            if (!accountContacts.containsKey(con.AccountId)) {
                accountContacts.put(con.AccountId, new List<Contact>());
            }

            accountContacts.get(con.AccountId).add(con);
        }

        Map<String, Portal_Access__c> existingPortalMap = new Map<String, Portal_Access__c>();

        for (Portal_Access__c portal : [

            SELECT Id,
                   Contact__c,
                   Opportunity__c

            FROM Portal_Access__c

            WHERE Opportunity__c IN :opportunityIds

        ]) {

            String key = portal.Contact__c + '-' + portal.Opportunity__c;

            existingPortalMap.put(key, portal);
        }

        // Contact + Opportunity combinations that have checklist records
        Set<String> checklistKeys = new Set<String>();

        for (Applicant_Checklist__c ac : [
            SELECT Contact__c,
                   Opportunity__c
            FROM Applicant_Checklist__c
            WHERE Opportunity__c IN :opportunityIds
        ]) {

            checklistKeys.add(
                ac.Contact__c + '-' + ac.Opportunity__c
            );
        }

        List<Portal_Access__c> portalsToInsert = new List<Portal_Access__c>();
        List<Portal_Access__c> portalsToUpdate = new List<Portal_Access__c>();

        Map<Id, Contact> contactsToUpdate = new Map<Id, Contact>();

        for (Opportunity opp : newList) {

            if (opp.StageName != 'Documents Requested' ||
                oldMap.get(opp.Id).StageName == 'Documents Requested') {
                continue;
            }

            List<Contact> contacts = accountContacts.get(opp.AccountId);

            if (contacts == null) {
                continue;
            }

            for (Contact con : contacts) {

                String key = con.Id + '-' + opp.Id;

                // Don't proceed if there are no checklist records
                if (!checklistKeys.contains(key)) {
                    continue;
                }
                String encodedId = EncodingUtil.base64Encode(
                    Blob.valueOf(con.Id + ':' + opp.Id)
                );

                String uploadUrl =
                    Label.ExperienceCloudUploadURL +
                    '?id=' +
                    EncodingUtil.urlEncode(encodedId, 'UTF-8');

                con.Upload_URL__c = uploadUrl;
                contactsToUpdate.put(con.Id, con);

                if (existingPortalMap.containsKey(key)) {

                    Portal_Access__c portal = existingPortalMap.get(key);

                    portal.Access_Token__c = PortalTokenUtil.generateToken();
                    portal.Status__c = 'Active';
                    portal.Expiry_Date__c = System.now().addDays(15);

                    portalsToUpdate.add(portal);

                } else {

                    Portal_Access__c portal = new Portal_Access__c();

                    portal.Contact__c = con.Id;
                    portal.Opportunity__c = opp.Id;
                    portal.Access_Token__c = PortalTokenUtil.generateToken();
                    portal.Status__c = 'Active';
                    portal.Expiry_Date__c = System.now().addDays(15);

                    portalsToInsert.add(portal);
                }
            }
        }

        if (!portalsToInsert.isEmpty()) {
            insert portalsToInsert;
        }

        if (!portalsToUpdate.isEmpty()) {
            update portalsToUpdate;
        }

        if (!contactsToUpdate.isEmpty()) {
            update contactsToUpdate.values();
            sendDocumentRequestEmails(contactsToUpdate.keySet());
        }
    }

    private static void sendDocumentRequestEmails(Set<Id> contactIds) {

        if (contactIds.isEmpty()) {
            return;
        }

        List<EmailTemplate> templates = [
            SELECT Id
            FROM EmailTemplate
            WHERE Name = 'Documents Capture Email'
            LIMIT 1
        ];

        if (templates.isEmpty()) {
            System.debug('Documents Capture Email template not found.');
            return;
        }

        Id templateId = templates[0].Id;

        List<Messaging.SingleEmailMessage> emails =
            new List<Messaging.SingleEmailMessage>();

        for (Id contactId : contactIds) {

            Messaging.SingleEmailMessage mail =
                new Messaging.SingleEmailMessage();

            mail.setTargetObjectId(contactId);
            mail.setTemplateId(templateId);
            mail.setSaveAsActivity(true);

            emails.add(mail);
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }
}