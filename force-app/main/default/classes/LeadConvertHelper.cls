/**
 * Author: Bhargav
 * Purpose: Invocable Apex class used to convert Leads through Salesforce standard conversion process.
 * Handles Lead conversion, creates Account, Contact, and Opportunity records, updates Account details,
 * updates Opportunity Record Type based on Lead Type__c, and returns conversion results back to Flow.
 */
public class LeadConvertHelper {

    public class InputWrapper {
        @InvocableVariable(required=true)
        public Id leadId;
    }

    public class OutputWrapper {
        @InvocableVariable
        public Id accountId;

        @InvocableVariable
        public Id contactId;

        @InvocableVariable
        public Id opportunityId;

        @InvocableVariable
        public Boolean isSuccess;

        @InvocableVariable
        public String errorMessage;
    }

    @InvocableMethod(
        label='Convert Lead Custom'
        description='Converts a Lead using standard conversion engine'
    )
    public static List<OutputWrapper> convertLead(List<InputWrapper> inputs) {

        List<OutputWrapper> results = new List<OutputWrapper>();

        // Cache Opportunity Record Types by Developer Name
        Map<String, Schema.RecordTypeInfo> oppRTMap =
            Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName();

        for (InputWrapper input : inputs) {

            OutputWrapper output = new OutputWrapper();

            try {

                Lead ldRecord = [
                    SELECT Id,
                           Company,
                           FirstName,
                           LastName,
                           Type__c
                    FROM Lead
                    WHERE Id = :input.leadId
                    LIMIT 1
                ];

                String leadTypeVal = ldRecord.Type__c != null ? ldRecord.Type__c : '';

                String baseName;

                if (String.isBlank(ldRecord.Company)
                    || ldRecord.Company.equalsIgnoreCase('Not Applicable')
                    || ldRecord.Company.equalsIgnoreCase('NA')
                    || ldRecord.Company.equalsIgnoreCase('Not Provided')) {

                    baseName = ldRecord.FirstName != null
                        ? ldRecord.FirstName + ' ' + ldRecord.LastName
                        : ldRecord.LastName;

                } else {
                    baseName = ldRecord.Company;
                }

                String accountFinalName = baseName;

                String opportunityFinalName = String.isNotBlank(leadTypeVal)
                    ? baseName + ' - ' + leadTypeVal + ' Opportunity'
                    : baseName + ' Opportunity';

                Database.LeadConvert lc = new Database.LeadConvert();
                lc.setLeadId(input.leadId);
                lc.setConvertedStatus('Converted');
                lc.setOpportunityName(opportunityFinalName);
                lc.setDoNotCreateOpportunity(false);

                Database.LeadConvertResult lcr = Database.convertLead(lc);

                if (lcr.isSuccess()) {

                    output.accountId = lcr.getAccountId();
                    output.contactId = lcr.getContactId();
                    output.opportunityId = lcr.getOpportunityId();
                    output.isSuccess = true;

                    // Update Account
                    if (output.accountId != null) {
                        Account acc = new Account(
                            Id = output.accountId,
                            Name = accountFinalName,
                            Type__c = ldRecord.Type__c
                        );
                        update acc;
                    }

                    // Update Opportunity Record Type
                    if (output.opportunityId != null &&
                        String.isNotBlank(leadTypeVal) &&
                        oppRTMap.containsKey(leadTypeVal)) {

                        Opportunity opp = new Opportunity(
                            Id = output.opportunityId,
                            RecordTypeId = oppRTMap.get(leadTypeVal).getRecordTypeId()
                        );

                        update opp;
                    }

                } else {

                    output.isSuccess = false;

                    if (lcr.getErrors() != null && !lcr.getErrors().isEmpty()) {
                        output.errorMessage = lcr.getErrors()[0].getMessage();
                    } else {
                        output.errorMessage = 'Lead conversion failed.';
                    }
                }

            } catch (Exception e) {

                output.isSuccess = false;

                if (e.getMessage().contains('DUPLICATES_DETECTED')) {
                    output.errorMessage =
                        'A duplicate record already exists. Please review before converting.';
                } else {
                    output.errorMessage = e.getMessage();
                }
            }

            results.add(output);
        }

        return results;
    }
}