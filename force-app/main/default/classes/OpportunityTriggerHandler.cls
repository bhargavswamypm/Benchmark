/**
 * Author: Bhargav
 * Purpose:
 * Generates secure upload URLs for Contacts and sends document request emails
 * when an Opportunity moves to "Documents Requested".
 */
public class OpportunityTriggerHandler {

    public static void handleDocumentsRequestedStage(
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

        // Contact + Opportunity combinations having checklist records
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

                // Skip contacts without checklist records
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
            }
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