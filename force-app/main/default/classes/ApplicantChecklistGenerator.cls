/**
 * Author: Bhargav
 * Purpose: Invocable Apex class used to generate Applicant Checklist records automatically.
 * 
 * This class receives Opportunity and related Contact details from Salesforce Flow,
 * identifies the products associated with the Opportunity, fetches the required
 * documents from Checklist Master, and creates Applicant Checklist records for
 * each contact-product-document combination.
 * Implements duplicate prevention by checking existing Applicant Checklist records
 * and maintaining a transaction-level key set to avoid creating duplicate records
 * during the same execution.
 */
public with sharing class ApplicantChecklistGenerator {

    @InvocableMethod(label='Generate Applicant Checklist')
    public static void generate(List<Request> requests) {

        Set<Id> oppIdSet = new Set<Id>();
        Map<Id, Set<Id>> contactsByOpportunity = new Map<Id, Set<Id>>(); // Set, not List

        for (Request req : requests) {

            if (req.opportunityId == null || req.contactIds == null) {
                continue;
            }

            oppIdSet.add(req.opportunityId);

            if (!contactsByOpportunity.containsKey(req.opportunityId)) {
                contactsByOpportunity.put(req.opportunityId, new Set<Id>());
            }

            contactsByOpportunity.get(req.opportunityId).addAll(req.contactIds);

        }

        if (oppIdSet.isEmpty()) {
            return;
        }

        Map<Id, Set<Id>> productsByOpportunity = new Map<Id, Set<Id>>();
        Set<Id> allProductIds = new Set<Id>();

        for (OpportunityLineItem oli : [
            SELECT OpportunityId, Product2Id
            FROM OpportunityLineItem
            WHERE OpportunityId IN :oppIdSet
            AND Product2Id != null
        ]) {

            if (!productsByOpportunity.containsKey(oli.OpportunityId)) {
                productsByOpportunity.put(oli.OpportunityId, new Set<Id>());
            }

            productsByOpportunity.get(oli.OpportunityId).add(oli.Product2Id);
            allProductIds.add(oli.Product2Id);

        }

        Map<Id, List<Checklist_Master__c>> checklistByProduct = new Map<Id, List<Checklist_Master__c>>();

        for (Checklist_Master__c cm : [
            SELECT Id, Product__c, Document_Master__c, Document_Master__r.name, Requirement_Rule__c
            FROM Checklist_Master__c
            WHERE Product__c IN :allProductIds
        ]) {

            if (!checklistByProduct.containsKey(cm.Product__c)) {
                checklistByProduct.put(cm.Product__c, new List<Checklist_Master__c>());
            }

            checklistByProduct.get(cm.Product__c).add(cm);

        }

        // Global, transaction-wide dedup set — seeded from DB, then grown as we stage inserts
        Set<String> existingKeys = new Set<String>();

        for (Applicant_Checklist__c existing : [
            SELECT Opportunity__c, Contact__c, Document_Master__c
            FROM Applicant_Checklist__c
            WHERE Opportunity__c IN :oppIdSet
        ]) {

            existingKeys.add(
                existing.Opportunity__c + '_' +
                existing.Contact__c + '_' +
                existing.Document_Master__c
            );

        }

        List<Applicant_Checklist__c> toInsert = new List<Applicant_Checklist__c>();

        for (Id oppId : oppIdSet) {

            Set<Id> contactIds = contactsByOpportunity.get(oppId);
            Set<Id> productIds = productsByOpportunity.get(oppId);

            if (contactIds == null || productIds == null) {
                continue;
            }

            for (Id contactId : contactIds) { // now guaranteed unique per opp

                for (Id productId : productIds) {

                    List<Checklist_Master__c> checklistItems = checklistByProduct.get(productId);

                    if (checklistItems == null) {
                        continue;
                    }

                    for (Checklist_Master__c cm : checklistItems) {

                        String key = oppId + '_' + contactId + '_' + cm.Document_Master__c;

                        if (existingKeys.contains(key)) {
                            continue; // already exists OR already staged in this same run
                        }

                        toInsert.add(new Applicant_Checklist__c(
                            Opportunity__c = oppId,
                            Contact__c = contactId,
                            Document_Master__c = cm.Document_Master__c,
                            Checklist_Master__c = cm.Id,
                            Status__c = 'Pending',
                            Name = cm.Document_Master__r.name
                        ));

                        existingKeys.add(key); // stage it immediately so nothing can duplicate it again

                    }

                }

            }

        }

        if (!toInsert.isEmpty()) {
            insert toInsert;
        }

    }

    public class Request {

        @InvocableVariable(required=true)
        public Id opportunityId;

        @InvocableVariable(required=true)
        public List<Id> contactIds;

    }

}