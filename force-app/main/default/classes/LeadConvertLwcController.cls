/**
 * Author: Bhargav
 * Purpose: Apex controller used by LWC to execute the Lead Conversion Flow.
 * Passes the Lead Id to Flow, captures the generated Opportunity Id or error message,
 * and returns the conversion result back to the Lightning component.
 */
public with sharing class LeadConvertLwcController {
    public class ConvertResult {
        @AuraEnabled public Id opportunityId;
        @AuraEnabled public String errorMessage;
    }

    @AuraEnabled
    public static ConvertResult runConversion(Id leadId) {
        Map<String, Object> flowInputs = new Map<String, Object>();
        flowInputs.put('recordId', leadId);

        Flow.Interview.Lead_Conversion_Auto flowRun =
            new Flow.Interview.Lead_Conversion_Auto(flowInputs);
        flowRun.start();

        ConvertResult res = new ConvertResult();
        res.opportunityId = (Id) flowRun.getVariableValue('var_OpportunityId');
        res.errorMessage = (String) flowRun.getVariableValue('var_ErrorMessage');
        return res;
    }
}