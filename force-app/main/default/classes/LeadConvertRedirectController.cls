/**
 * Author: Bhargav
 * Purpose: Visualforce controller that triggers the Lead Conversion Flow from a Lead record.
 * Passes the Lead Id to Flow, handles Opportunity redirection after successful conversion,
 * and displays error messages when the conversion process fails.
 */
public class LeadConvertRedirectController {
    public Id leadId { get; set; }

    public LeadConvertRedirectController(ApexPages.StandardController stdController) {
        this.leadId = stdController.getId();
    }

    public PageReference runFlow() {
        try {
            Map<String, Object> flowInputs = new Map<String, Object>();
            flowInputs.put('recordId', leadId);

            Flow.Interview.Lead_Conversion_Auto flowRun =
                new Flow.Interview.Lead_Conversion_Auto(flowInputs);
            flowRun.start();

            String oppId = (String) flowRun.getVariableValue('var_OpportunityId');
            String errorMsg = (String) flowRun.getVariableValue('var_ErrorMessage');

            if (String.isNotBlank(oppId)) {
                PageReference oppPage = new PageReference('/' + oppId);
                oppPage.setRedirect(true);
                return oppPage;
            } else {
                ApexPages.addMessage(new ApexPages.Message(
                    ApexPages.Severity.ERROR,
                    String.isNotBlank(errorMsg) ? errorMsg : 'Lead conversion failed. Please check the lead details.'
                ));
                return null;
            }
        } catch (Exception e) {
            ApexPages.addMessage(new ApexPages.Message(
                ApexPages.Severity.ERROR,
                'DEBUG: ' + e.getMessage() + ' | Line: ' + e.getLineNumber()
            ));
            return null;
        }
    }
}