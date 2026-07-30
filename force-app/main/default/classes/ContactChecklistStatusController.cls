/**
 * Author: Bhargav
 * Purpose: Controller class to evaluate and display applicant checklist completion status.
 * Fetches contacts related to an Opportunity, checks their Applicant Checklist records,
 * evaluates Mandatory and Any One document requirements, and returns completion status
 * details for UI display.
 */
public with sharing class ContactChecklistStatusController {

    private static final String RULE_ALL     = 'ALL';
    private static final String RULE_ANY_ONE = 'ANY_ONE';
    private static final String STATUS_VERIFIED = 'Verified';

    @AuraEnabled
    public static List<ContactChecklistWrapper> getContactChecklistStatus(
        Id opportunityId
    ){

        if(opportunityId == null){
            throw new AuraHandledException('Opportunity Id is required.');
        }

        List<Opportunity> opps = [
            SELECT Id, AccountId
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];

        if(opps.isEmpty() || opps[0].AccountId == null){
            return new List<ContactChecklistWrapper>();
        }

        Id accountId = opps[0].AccountId;

        List<Contact> contacts = [
    SELECT Id, Name
    FROM Contact
    WHERE Id IN (
        SELECT ContactId
        FROM OpportunityContactRole
        WHERE OpportunityId = :opportunityId
    )
    ORDER BY Name
];

        if(contacts.isEmpty()){
            return new List<ContactChecklistWrapper>();
        }

        Set<Id> contactIds = new Map<Id, Contact>(contacts).keySet();

        List<Applicant_Checklist__c> checklistRecords = [
            SELECT  Id,
                    Contact__c,
                    Status__c,
                    Checklist_Master__r.Requirement_Rule__c,
                    Checklist_Master__r.Requirement_Group__c
            FROM Applicant_Checklist__c
            WHERE Opportunity__c = :opportunityId
            AND Contact__c IN :contactIds
        ];

        Map<Id, List<Applicant_Checklist__c>> recordsByContact =
            new Map<Id, List<Applicant_Checklist__c>>();

        for(Applicant_Checklist__c record : checklistRecords){

            if(!recordsByContact.containsKey(record.Contact__c)){
                recordsByContact.put(
                    record.Contact__c,
                    new List<Applicant_Checklist__c>()
                );
            }

            recordsByContact.get(record.Contact__c).add(record);

        }

        List<ContactChecklistWrapper> result =
            new List<ContactChecklistWrapper>();

        for(Contact contact : contacts){

            result.add(
                evaluateContact(
                    contact,
                    recordsByContact.get(contact.Id)
                )
            );

        }

        return result;

    }

    private static ContactChecklistWrapper evaluateContact(
        Contact contact,
        List<Applicant_Checklist__c> records
    ){

        ContactChecklistWrapper wrapper = new ContactChecklistWrapper();
        wrapper.contactId = contact.Id;
        wrapper.contactName = contact.Name;

        if(records == null || records.isEmpty()){

            wrapper.isComplete = false;
            wrapper.statusLabel = 'Not Started';
            wrapper.detail = 'No checklist generated yet.';

            return wrapper;

        }

        Integer mandatoryTotal = 0;
        Integer mandatoryVerified = 0;

        Set<String> anyOneGroups = new Set<String>();
        Set<String> anyOneGroupsVerifiedSet = new Set<String>();

        for(Applicant_Checklist__c record : records){

            String rule =
                record.Checklist_Master__r != null
                    ? record.Checklist_Master__r.Requirement_Rule__c
                    : null;

            Boolean isVerified =
                record.Status__c == STATUS_VERIFIED;

            if(rule == RULE_ALL){

                mandatoryTotal++;

                if(isVerified){
                    mandatoryVerified++;
                }

            }
            else if(rule == RULE_ANY_ONE){

                String groupname =
                    record.Checklist_Master__r.Requirement_Group__c;

                anyOneGroups.add(groupname);

                if(isVerified){
                    anyOneGroupsVerifiedSet.add(groupname);
                }

            }

            // OPTIONAL rule (or unmapped rule) does not affect completion.

        }

        Integer anyOneGroupsTotal = anyOneGroups.size();
        Integer anyOneGroupsVerified = anyOneGroupsVerifiedSet.size();

        Boolean mandatoryComplete =
            (mandatoryTotal == mandatoryVerified);

        Boolean anyOneComplete =
            (anyOneGroupsTotal == anyOneGroupsVerified);

        wrapper.isComplete = mandatoryComplete && anyOneComplete;
        wrapper.statusLabel = wrapper.isComplete ? 'Complete' : 'Incomplete';

        wrapper.mandatoryTotal = mandatoryTotal;
        wrapper.mandatoryVerified = mandatoryVerified;
        wrapper.anyOneGroupsTotal = anyOneGroupsTotal;
        wrapper.anyOneGroupsVerified = anyOneGroupsVerified;

        List<String> detailParts = new List<String>();

        detailParts.add(
            'Mandatory: ' + mandatoryVerified + '/' + mandatoryTotal
        );

        if(anyOneGroupsTotal > 0){

            detailParts.add(
                'Any One groups: ' + anyOneGroupsVerified + '/' + anyOneGroupsTotal
            );

        }

        wrapper.detail = String.join(detailParts, '  •  ');

        return wrapper;

    }

    public class ContactChecklistWrapper {

        @AuraEnabled public Id contactId;
        @AuraEnabled public String contactName;
        @AuraEnabled public Boolean isComplete;
        @AuraEnabled public String statusLabel;
        @AuraEnabled public String detail;
        @AuraEnabled public Integer mandatoryTotal;
        @AuraEnabled public Integer mandatoryVerified;
        @AuraEnabled public Integer anyOneGroupsTotal;
        @AuraEnabled public Integer anyOneGroupsVerified;

    }

}