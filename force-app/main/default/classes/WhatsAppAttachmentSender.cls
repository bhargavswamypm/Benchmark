/**
 * Author: Bhargav
 * Purpose: Queueable Apex class that sends WhatsApp messages with media attachments through Meta WhatsApp API.
 * Handles asynchronous API callouts, builds media message payloads, updates message status, stores WhatsApp message IDs, and manages errors.
 */
public class WhatsAppAttachmentSender implements Queueable, Database.AllowsCallouts {

    private Id     messageId;
    private String toPhone;
    private String messageBody;
    private String fileName;
    private String mimeType;
    private String metaMediaType;
    private String mediaId;
    private String phoneNumberId;

    public WhatsAppAttachmentSender(Id messageId, String toPhone,
        String messageBody, String fileName, String mimeType,
        String metaMediaType, String mediaId, String phoneNumberId) {
        this.messageId     = messageId;
        this.toPhone       = toPhone;
        this.messageBody   = messageBody;
        this.fileName      = fileName;
        this.mimeType      = mimeType;
        this.metaMediaType = metaMediaType;
        this.mediaId       = mediaId;
        this.phoneNumberId = phoneNumberId;
    }

    public static void sendAsync(Id messageId, String toPhone,
        String messageBody, String fileName, String mimeType,
        String metaMediaType, String mediaId, String phoneNumberId) {
        System.enqueueJob(new WhatsAppAttachmentSender(
            messageId, toPhone, messageBody, fileName,
            mimeType, metaMediaType, mediaId, phoneNumberId
        ));
    }

    public void execute(QueueableContext ctx) {
        try {
            Map<String, Object> mediaObj = new Map<String, Object>{
                'id' => mediaId
            };
            if (metaMediaType == 'document') mediaObj.put('filename', fileName);
            if (String.isNotBlank(messageBody)) mediaObj.put('caption', messageBody);

            Map<String, Object> payload = new Map<String, Object>{
                'messaging_product' => 'whatsapp',
                'recipient_type'    => 'individual',
                'to'                => toPhone,
                'type'              => metaMediaType,
                metaMediaType       => mediaObj
            };

            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:Meta_Graph_API/v25.0/' + phoneNumberId + '/messages');
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setBody(JSON.serialize(payload));
            req.setTimeout(15000);

            HttpResponse res = new Http().send(req);
            String wamid  = '';
            String status = 'Failed';

            if (res.getStatusCode() == 200) {
                Map<String, Object> body =
                    (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                if (body.containsKey('messages')) {
                    List<Object> msgs = (List<Object>) body.get('messages');
                    if (!msgs.isEmpty()) {
                        wamid  = String.valueOf(((Map<String,Object>)msgs[0]).get('id'));
                        status = 'Sent';
                    }
                }
            }

            update new WhatsApp_Message__c(
                Id                     = messageId,
                Status__c              = status,
                WhatsApp_Message_Id__c = wamid,
                WhatsApp_Response__c   = res.getBody()
            );

        } catch (Exception e) {
            update new WhatsApp_Message__c(
                Id               = messageId,
                Status__c        = 'Failed',
                Error_Message__c = e.getMessage().left(1000)
            );
        }
    }
}