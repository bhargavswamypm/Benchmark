/**
 * Author      : Bhargav
 * Description : Backend controller for the Verify Documents LWC.
 * Retrieves applicant checklist data, groups documents by Opportunity,
 * and updates document verification status, remarks, reviewer, and review date.
 */
public with sharing class ApplicantChecklistController {
    
        @AuraEnabled(cacheable=true)
        public static List<OpportunityChecklistWrapper> getVerificationData(Id contactId) {
    
            if (contactId == null) {
                throw new AuraHandledException('Contact Id is required.');
            }
    
            Map<Id, String> opportunityNameById = new Map<Id, String>();
            Map<Id, String> opportunityStageById = new Map<Id, String>();
            Map<Id, List<Applicant_Checklist__c>> itemsByOpportunity =
                new Map<Id, List<Applicant_Checklist__c>>();
    
            for (Applicant_Checklist__c item : [
                SELECT  Id,
                        Opportunity__c,
                        Opportunity__r.Name,
                        Opportunity__r.StageName,
                        Document_Master__c,
                        Document_Master__r.Name,
                        Document_Master__r.Document_Category__c,
                        Checklist_Master__c,
                        Checklist_Master__r.Requirement_Rule__c,
                        Checklist_Master__r.Requirement_Group__c,
                        Status__c,
                        Remarks__c,
                        Reviewed_By__c,
                        Reviewed_Date__c
                FROM Applicant_Checklist__c
                WHERE Contact__c = :contactId
                ORDER BY
                    Opportunity__r.Name,
                    Document_Master__r.Document_Category__c,
                    Document_Master__r.Name
            ]) {
    
                Id oppId = item.Opportunity__c;
    
                if (!itemsByOpportunity.containsKey(oppId)) {
                    itemsByOpportunity.put(oppId, new List<Applicant_Checklist__c>());
                    opportunityNameById.put(oppId, item.Opportunity__r.Name);
                    opportunityStageById.put(oppId, item.Opportunity__r.StageName);
                }
    
                itemsByOpportunity.get(oppId).add(item);
    
            }
    
            List<OpportunityChecklistWrapper> result = new List<OpportunityChecklistWrapper>();
    
            for (Id oppId : itemsByOpportunity.keySet()) {
    
                OpportunityChecklistWrapper wrapper = new OpportunityChecklistWrapper();
                wrapper.opportunityId = oppId;
                wrapper.opportunityName = opportunityNameById.get(oppId);
                wrapper.stageName = opportunityStageById.get(oppId);
                wrapper.items = new List<ChecklistItemWrapper>();
    
                for (Applicant_Checklist__c item : itemsByOpportunity.get(oppId)) {
    
                    ChecklistItemWrapper itemWrapper = new ChecklistItemWrapper();
                    itemWrapper.applicantChecklistId = item.Id;
                    itemWrapper.documentName = item.Document_Master__r.Name;
                    itemWrapper.category = item.Document_Master__r.Document_Category__c;
                    itemWrapper.requirementRule = item.Checklist_Master__r?.Requirement_Rule__c;
                    itemWrapper.groupNumber = getGroupNumber(item.Checklist_Master__r?.Requirement_Group__c);
                    itemWrapper.status = item.Status__c;
                    itemWrapper.remarks = item.Remarks__c;
                    itemWrapper.reviewedDate = item.Reviewed_Date__c;
    
                    wrapper.items.add(itemWrapper);
    
                }
    
                result.add(wrapper);
    
            }
    
            return result;
    
        }
    
    @AuraEnabled
    public static void saveVerification(
        List<Id> applicantChecklistIds,
        List<String> statuses,
        List<String> remarksList
    ) {
    
        if (applicantChecklistIds == null || applicantChecklistIds.isEmpty()) {
            return;
        }
    
        if (applicantChecklistIds.size() != statuses.size() ||
            applicantChecklistIds.size() != remarksList.size()) {
            throw new AuraHandledException('Mismatched update arrays received.');
        }
    
        List<Applicant_Checklist__c> recordsToUpdate = new List<Applicant_Checklist__c>();
    
        for (Integer i = 0; i < applicantChecklistIds.size(); i++) {
    
            if (applicantChecklistIds[i] == null) {
                throw new AuraHandledException('Applicant Checklist Id is missing at index ' + i);
            }
    
            Applicant_Checklist__c record = new Applicant_Checklist__c(
                Id = applicantChecklistIds[i]
            );
    
            record.Status__c = statuses[i];
            record.Remarks__c = remarksList[i];
            record.Reviewed_By__c = UserInfo.getUserId();
            record.Reviewed_Date__c = System.now();
    
            recordsToUpdate.add(record);
    
        }
    
        update recordsToUpdate;
    
    }
    
        private static Integer getGroupNumber(String requirementGroup) {
    
            if (String.isBlank(requirementGroup) || !requirementGroup.contains('_ALT_')) {
                return 1;
            }
    
            List<String> parts = requirementGroup.split('_ALT_');
    
            if (parts.size() != 2) {
                return 1;
            }
    
            try {
                return Integer.valueOf(parts[1]);
            } catch (Exception e) {
                return 1;
            }
    
        }
        @AuraEnabled
    public static void testDirectUpdate(Id applicantChecklistId, String status, String remarks) {
    
        System.debug('testDirectUpdate received: ' + applicantChecklistId + ' / ' + status + ' / ' + remarks);
    
        if (applicantChecklistId == null) {
            throw new AuraHandledException('Direct param also null - not a wrapper issue');
        }
    
        update new Applicant_Checklist__c(
            Id = applicantChecklistId,
            Status__c = status,
            Remarks__c = remarks
        );
    
    }
    
        public class OpportunityChecklistWrapper {
            @AuraEnabled public Id opportunityId;
            @AuraEnabled public String opportunityName;
            @AuraEnabled public String stageName;
            @AuraEnabled public List<ChecklistItemWrapper> items;
        }
    
        public class ChecklistItemWrapper {
            @AuraEnabled public Id applicantChecklistId;
            @AuraEnabled public String documentName;
            @AuraEnabled public String category;
            @AuraEnabled public String requirementRule;
            @AuraEnabled public Integer groupNumber;
            @AuraEnabled public String status;
            @AuraEnabled public String remarks;
            @AuraEnabled public Datetime reviewedDate;
        }
    
        public class ChecklistItemUpdate {
            @AuraEnabled public Id applicantChecklistId;
            @AuraEnabled public String status;
            @AuraEnabled public String remarks;
        }
    
    }