/**
 * Author: Bhargav
 * Purpose: Queueable Apex class that sends WhatsApp template messages through Meta WhatsApp API.
 * Handles template payload creation, dynamic customer variables, media headers, API callouts, message ID tracking, status updates, and error handling.
 */
public class WhatsAppTemplateSender implements Queueable, Database.AllowsCallouts {
    private Id      messageId;
    private String  toPhone;
    private String  templateName;
    private String  languageCode;
    private String  phoneNumberId;
    private Boolean variableExists;
    private Id      recipientId;   // Lead or Contact Id

    // NEW: media support
    private String  headerType;    // 'image', 'video', 'document' or null
    private String  mediaUrl;      // public/CDN link to the media

    public WhatsAppTemplateSender(Id messageId, String toPhone,
                                   String templateName, String languageCode,
                                   String phoneNumberId, Boolean variableExists,
                                   Id recipientId, String headerType, String mediaUrl) {
        this.messageId      = messageId;
        this.toPhone        = toPhone;
        this.templateName   = templateName;
        this.languageCode   = languageCode;
        this.phoneNumberId  = phoneNumberId;
        this.variableExists = variableExists;
        this.recipientId    = recipientId;
        this.headerType     = headerType;
        this.mediaUrl       = mediaUrl;
    }

    public static void sendAsync(Id messageId, String toPhone,
                                  String templateName, String languageCode,
                                  String phoneNumberId, Boolean variableExists,
                                  Id recipientId, String headerType, String mediaUrl) {
        System.enqueueJob(
            new WhatsAppTemplateSender(messageId, toPhone, templateName,
                                       languageCode, phoneNumberId,
                                       variableExists, recipientId,
                                       headerType, mediaUrl)
        );
    }

    public void execute(QueueableContext ctx) {

        String recipientName = '';
        if (variableExists == true && recipientId != null) {
            String objType = recipientId.getSObjectType().getDescribe().getName();
            if (objType == 'Lead') {
                Lead l = [SELECT Name FROM Lead WHERE Id = :recipientId LIMIT 1];
                recipientName = l.Name;
            } else if (objType == 'Contact') {
                Contact c = [SELECT Name FROM Contact WHERE Id = :recipientId LIMIT 1];
                recipientName = c.Name;
            }
        }

        Map<String, Object> templateMap = new Map<String, Object>{
            'name'     => templateName,
            'language' => new Map<String, Object>{ 'code' => languageCode }
        };

        List<Object> components = new List<Object>();

        // ── NEW: header/media component ─────────────────────────────
if (
    String.isNotBlank(headerType) &&
    headerType.trim().toLowerCase() != 'none' &&
    String.isNotBlank(mediaUrl)
) {
    String normalizedHeaderType = headerType.trim().toLowerCase();

    Map<String, Object> mediaObj = new Map<String, Object>{
        'link' => mediaUrl
    };

    components.add(new Map<String, Object>{
        'type' => 'header',
        'parameters' => new List<Object>{
            new Map<String, Object>{
                'type' => normalizedHeaderType,
                normalizedHeaderType => mediaObj
            }
        }
    });
}

        // ── body component (unchanged) ──────────────────────────────
        if (variableExists == true && String.isNotBlank(recipientName)) {
            components.add(new Map<String, Object>{
                'type'       => 'body',
                'parameters' => new List<Object>{
                    new Map<String, Object>{
                        'type' => 'text',
                        'text' => recipientName
                    }
                }
            });
        }

        if (!components.isEmpty()) {
            templateMap.put('components', components);
        }

        Map<String, Object> payload = new Map<String, Object>{
            'messaging_product' => 'whatsapp',
            'to'                => toPhone,
            'type'              => 'template',
            'template'          => templateMap
        };

        String endpoint = 'callout:Meta_Graph_API/v25.0/' + phoneNumberId + '/messages';
        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(payload));
        req.setTimeout(10000);

        String wamid    = '';
        String status   = 'Failed';
        String respBody = '';

        try {
            HttpResponse res = new Http().send(req);
            respBody = res.getBody();
            if (res.getStatusCode() == 200) {
                Map<String, Object> resp =
                    (Map<String, Object>) JSON.deserializeUntyped(respBody);
                if (resp.containsKey('messages')) {
                    List<Object> msgs = (List<Object>) resp.get('messages');
                    if (!msgs.isEmpty()) {
                        wamid  = String.valueOf(((Map<String, Object>) msgs[0]).get('id'));
                        status = 'Sent';
                    }
                }
            }
        } catch (Exception e) {
            respBody = e.getMessage();
        }

        update new WhatsApp_Message__c(
            Id                     = messageId,
            Status__c              = status,
            WhatsApp_Message_Id__c = wamid,
            WhatsApp_Response__c   = respBody
        );
    }
}