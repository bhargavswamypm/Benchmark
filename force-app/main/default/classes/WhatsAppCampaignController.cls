/**
 * Author: Bhargav
 * Purpose: Controller class that manages WhatsApp campaign execution from Salesforce.
 * Provides Flow and Lightning integration to launch campaigns, validate recipients, trigger batch processing, preview recipient count, and retrieve WhatsApp message templates.
 */
public class WhatsAppCampaignController {
 
    public class CampaignInput {
        @InvocableVariable(label='Campaign Id' required=true)
        public String campaignId;
 
        @InvocableVariable(label='Template Name' required=true)
        public String templateName;
 
        @InvocableVariable(label='Variable' required=false)
        public Boolean variable;
 
        @InvocableVariable(label='Variable 2' required=false)
        public String variable2;
 
        @InvocableVariable(label='Variable 3' required=false)
        public String variable3;
    }
 
    public class CampaignOutput {
        @InvocableVariable(label='Recipient Count')
        public Integer recipientCount;
 
        @InvocableVariable(label='Success Message')
        public String  successMessage;
 
        @InvocableVariable(label='Error Message')
        public String  errorMessage;
    }
 
    @InvocableMethod(
        label='Launch WhatsApp Campaign'
        description='Launches a WhatsApp campaign batch for Campaign Members with Yet to be Sent status.'
    )
    public static List<CampaignOutput> launchCampaign(
        List<CampaignInput> inputs
    ) {
        List<CampaignOutput> outputs = new List<CampaignOutput>();
 
        for (CampaignInput input : inputs) {
            CampaignOutput output = new CampaignOutput();
            try {
                // ── Count recipients ──────────────────────────────────
                Integer count = [
                    SELECT COUNT()
                    FROM CampaignMember
                    WHERE CampaignId = :input.campaignId
                    AND   Status     = 'Yet to be Sent'
                    AND   (LeadId != null OR ContactId != null)
                    LIMIT 1000
                ];
 
                if (count == 0) {
                    output.errorMessage =
                        'No members with "Yet to be Sent" status found.';
                    outputs.add(output);
                    continue;
                }
 
                // ── Launch batch ──────────────────────────────────────
                Database.executeBatch(
                    new WhatsAppCampaignBatch(
                        input.campaignId,
                        input.templateName,
                        input.variable,
                        input.variable2,
                        input.variable3
                    ),
                    // Batch size 10 — one callout per record
                    // stays well within 100 callout limit per chunk
                    10
                );
 
                output.recipientCount = count;
                output.successMessage =
                    'Campaign launched! Sending to '
                    + count + ' recipient'
                    + (count > 1 ? 's' : '') + '.';
 
            } catch (Exception e) {
                output.errorMessage =
                    'Error launching campaign: ' + e.getMessage();
            }
 
            outputs.add(output);
        }
 
        return outputs;
    }
 
    // ── Preview count — called from Flow before launching ────────────
    @AuraEnabled
    public static Integer getRecipientCount(Id campaignId) {
        return [
            SELECT COUNT()
            FROM CampaignMember
            WHERE CampaignId = :campaignId
            AND   Status     = 'Yet to be Sent'
            AND   (LeadId != null OR ContactId != null)
            LIMIT 1000
        ];
    }
@AuraEnabled
public static String sendCampaignMessage(String campaignId, String templateName) {
    try {
        Integer count = [
            SELECT COUNT()
            FROM CampaignMember
            WHERE CampaignId = :campaignId
            AND Status = 'Yet to be Sent'
            AND (LeadId != null OR ContactId != null)
            LIMIT 1000
        ];

        if (count == 0) {
            return 'ERROR: No members with "Yet to be Sent" status found.';
        }

        Database.executeBatch(
            new WhatsAppCampaignBatch(
                campaignId,
                templateName,
                false, '', ''
            ),
            10
        );

        return 'SUCCESS: Sending to ' + count + ' recipient' + (count > 1 ? 's' : '') + '.';

    } catch (Exception e) {
        return 'ERROR: ' + e.getMessage();
    }
}

@AuraEnabled(cacheable=true)
public static List<WhatsApp_Template__mdt> getTemplates() {
    return [
        SELECT MasterLabel,
               Template_Name__c,
               Preview_Text__c,
               Language_Code__c,
        variable_Exists__c
        FROM   WhatsApp_Template__mdt
        ORDER  BY MasterLabel ASC
    ];
}
}