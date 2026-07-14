/**
 * Author: Bhargav
 * Purpose: Queueable Apex class that processes WhatsApp template messages asynchronously from Salesforce Flow.
 * Handles Meta WhatsApp API callouts, template processing, dynamic variables, message logging, and linking messages with Salesforce records.
 */
public class WhatsAppFlowSenderQueueable
    implements Queueable, Database.AllowsCallouts {

    private List<WhatsAppFlowSender.FlowInput> inputs;

    public WhatsAppFlowSenderQueueable(
        List<WhatsAppFlowSender.FlowInput> inputs
    ) {
        this.inputs = inputs;
    }

    public void execute(QueueableContext ctx) {
        WhatsApp_Config__mdt cfg =
            WhatsApp_Config__mdt.getInstance('Default');

        List<WhatsApp_Message__c> toInsert =
            new List<WhatsApp_Message__c>();

        for (WhatsAppFlowSender.FlowInput input : inputs) {
            try {
                String formatted = normalizePhone(input.phoneNumber);
                if (String.isBlank(formatted)) continue;

                // ── Language from MDT ─────────────────────────────────
                String languageCode = 'en_US';
                Boolean variable = false;
                List<WhatsApp_Template__mdt> tplList = [
                    SELECT Language_Code__c, Preview_Text__c,variable_Exists__c
                    FROM WhatsApp_Template__mdt
                    WHERE Template_Name__c = :input.templateName
                    LIMIT 1
                ];
                if (!tplList.isEmpty() &&
                    String.isNotBlank(tplList[0].Language_Code__c)) {
                    languageCode = tplList[0].Language_Code__c;
                    
                }
                
                if (!tplList.isEmpty() && tplList[0].variable_Exists__c == true) {
                    variable = true;  
                }

                // ── Build parameters ──────────────────────────────────
                List<Object> parameters = new List<Object>();

                if (variable == true && String.isNotBlank(input.customerName)) {
                    parameters.add(new Map<String, Object>{
                        'type' => 'text',
                        'text' => input.customerName
                    });
                }
                if (String.isNotBlank(input.variable1)) {
                    parameters.add(new Map<String, Object>{
                        'type' => 'text',
                        'text' => input.variable1
                    });
                }
                if (String.isNotBlank(input.variable2)) {
                    parameters.add(new Map<String, Object>{
                        'type' => 'text',
                        'text' => input.variable2
                    });
                }
                if (String.isNotBlank(input.variable3)) {
                    parameters.add(new Map<String, Object>{
                        'type' => 'text',
                        'text' => input.variable3
                    });
                }

                // ── Build template ────────────────────────────────────
                Map<String, Object> template =
                    new Map<String, Object>{
                        'name'     => input.templateName,
                        'language' => new Map<String, Object>{
                            'code' => languageCode
                        }
                    };

                if (!parameters.isEmpty()) {
                    template.put('components',
                        new List<Object>{
                            new Map<String, Object>{
                                'type'       => 'body',
                                'parameters' => parameters
                            }
                        }
                    );
                }

                // ── Send ──────────────────────────────────────────────
                Map<String, Object> payload =
                    new Map<String, Object>{
                        'messaging_product' => 'whatsapp',
                        'recipient_type'    => 'individual',
                        'to'                => formatted,
                        'type'              => 'template',
                        'template'          => template
                    };

                HttpRequest req = new HttpRequest();
                req.setEndpoint(
                    'callout:Meta_Graph_API/v25.0/'
                    + cfg.Phone_Number_Id__c + '/messages'
                );
                req.setMethod('POST');
                req.setHeader('Content-Type', 'application/json');
                req.setBody(JSON.serialize(payload));
                req.setTimeout(15000);

                HttpResponse res = new Http().send(req);

                String wamid    = '';
                String status   = 'Failed';
                String respBody = res.getBody();

                if (res.getStatusCode() == 200) {
                    Map<String, Object> respMap =
                        (Map<String, Object>)
                        JSON.deserializeUntyped(respBody);
                    if (respMap.containsKey('messages')) {
                        List<Object> msgs =
                            (List<Object>) respMap.get('messages');
                        if (!msgs.isEmpty()) {
                            wamid = String.valueOf(
                                ((Map<String,Object>)msgs[0]).get('id'));
                            status = 'Sent';
                        }
                    }
                }

                // ── Build message record ──────────────────────────────
                // ── Build message record ──────────────────────────────
                String msgBody = !tplList.isEmpty() && String.isNotBlank(tplList[0].Preview_Text__c)
                               ? tplList[0].Preview_Text__c
                               : '[Template] ' + input.templateName;

                WhatsApp_Message__c msg = new WhatsApp_Message__c(
                    Name                   = input.templateName.left(80),
                    Message_Body__c        = msgBody,
                    Message_Type__c        = 'Outbound',
                    Media_Type__c          = 'template',
                    Status__c              = status,
                    Timestamp__c           = System.now(),
                    To_Number__c           = formatted,
                    From_Number__c         = cfg.Business_Phone_Number__c,
                    WhatsApp_Message_Id__c = wamid,
                    WhatsApp_Response__c   = respBody.left(5000)
                );

                // ── Link to record ────────────────────────────────────
                if (String.isNotBlank(input.recordId)) {
                    Id recId = Id.valueOf(input.recordId);
                    String objType =
                        recId.getSObjectType().getDescribe().getName();
                    if      (objType == 'Lead')
                        msg.Lead__c        = input.recordId;
                    else if (objType == 'Contact')
                        msg.Contact__c     = input.recordId;
                    else if (objType == 'Opportunity')
                        msg.Opportunity__c = input.recordId;
                }

                toInsert.add(msg);

            } catch (Exception e) {
                System.debug('WhatsAppFlowSenderQueueable error: '
                    + e.getMessage()
                    + ' | ' + e.getStackTraceString());
            }
        }

        if (!toInsert.isEmpty()) insert toInsert;
    }

    private String normalizePhone(String phone) {
        if (String.isBlank(phone)) return '';
        String clean = phone.replaceAll('[^0-9]', '');
        if (clean.length() == 10 &&
            (clean.startsWith('6') || clean.startsWith('7') ||
             clean.startsWith('8') || clean.startsWith('9'))) {
            clean = '91' + clean;
        }
        return '+' + clean;
    }
}