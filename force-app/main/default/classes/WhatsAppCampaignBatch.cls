/**
 * Author: Bhargav
 * Purpose: Batch Apex class that sends WhatsApp template messages to Campaign Members using Meta WhatsApp API.
 * Handles bulk message processing, template configuration, dynamic variables, media attachments, API callouts, message logging, and campaign member status updates.
 */
public class WhatsAppCampaignBatch implements Database.Batchable<SObject>,
                                               Database.AllowsCallouts,
                                               Database.Stateful {
 
    private Id     campaignId;
    private String templateName;
    private Boolean variable;
    private String variable2;
    private String variable3;
 
    private Integer successCount = 0;
    private Integer failCount    = 0;
 
    public WhatsAppCampaignBatch(
        Id     campaignId,
        String templateName,
        Boolean variable,
        String variable2,
        String variable3
    ) {
        this.campaignId   = campaignId;
        this.templateName = templateName;
        this.variable   = variable;
        this.variable2    = variable2;
        this.variable3    = variable3;
    }
 
    public Database.QueryLocator start(Database.BatchableContext bc) {
        // Only fetch Yet to be Sent members — leads and contacts
        // Limit 1000 to prevent accidental mass sends
        return Database.getQueryLocator([
            SELECT Id, LeadId, ContactId, Status,
                   Lead.Phone, Lead.FirstName, Lead.LastName,
                   Contact.Phone, Contact.FirstName, Contact.LastName
            FROM CampaignMember
            WHERE CampaignId    = :campaignId
            AND   Status        = 'Yet to be Sent'
            AND   (LeadId != null OR ContactId != null)
            LIMIT 1000
        ]);
    }
 
    public void execute(
        Database.BatchableContext bc,
        List<CampaignMember> members
    ) {
        WhatsApp_Config__mdt cfg =
            WhatsApp_Config__mdt.getInstance('Default');
 
        // ── Get language from MDT ─────────────────────────────────────
        String languageCode = 'en_US';
List<WhatsApp_Template__mdt> tplList = [
    SELECT Language_Code__c,
           Preview_Text__c,
           Variable_Exists__c,
           Header_type__c,
           Media_URL__c
    FROM WhatsApp_Template__mdt
    WHERE Template_Name__c = :templateName
    LIMIT 1
];
String headerType = null;
String mediaUrl = null;

if (!tplList.isEmpty()) {

    if (String.isNotBlank(tplList[0].Language_Code__c)) {
        languageCode = tplList[0].Language_Code__c;
    }

    if (tplList[0].Variable_Exists__c) {
        variable = true;
    }

    headerType = tplList[0].Header_type__c;
    mediaUrl   = tplList[0].Media_URL__c;
}
 
        List<WhatsApp_Message__c> toInsert    = new List<WhatsApp_Message__c>();
        List<CampaignMember>      toUpdate    = new List<CampaignMember>();
        List<Id>                  sentMbrIds  = new List<Id>();
 
        for (CampaignMember mbr : members) {
            try {
                // ── Resolve phone and name ────────────────────────────
                String phone       = '';
                String firstName   = '';
                String lastName    = '';
                String linkedField = '';
                Id     linkedId    = null;
 
                if (mbr.LeadId != null && mbr.Lead.Phone != null) {
                    phone      = mbr.Lead.Phone;
                    firstName  = mbr.Lead.FirstName;
                    lastName   = mbr.Lead.LastName;
                    linkedId   = mbr.LeadId;
                    linkedField = 'Lead';
                } else if (mbr.ContactId != null
&& mbr.Contact.Phone != null) {
                    phone      = mbr.Contact.Phone;
                    firstName  = mbr.Contact.FirstName;
                    lastName   = mbr.Contact.LastName;
                    linkedId   = mbr.ContactId;
                    linkedField = 'Contact';
                }
 
                if (String.isBlank(phone)) continue;
 
                String formatted = normalizePhone(phone);
                if (String.isBlank(formatted)) continue;
 
                String customerName = ((firstName != null ? firstName : '')
                    + ' ' + (lastName != null ? lastName : '')).trim();
 
                // ── Build parameters ──────────────────────────────────
                List<Object> parameters = new List<Object>();
 
                
                if (variable == true) {
                    parameters.add(new Map<String, Object>{
                        'type' => 'text',
                        'text' => customerName
                    });
                }
                if (String.isNotBlank(variable2)) {
                    parameters.add(new Map<String, Object>{
                        'type' => 'text',
                        'text' => variable2
                    });
                }
                if (String.isNotBlank(variable3)) {
                    parameters.add(new Map<String, Object>{
                        'type' => 'text',
                        'text' => variable3
                    });
                }
 
                // ── Build template ────────────────────────────────────
                Map<String, Object> template =
                    new Map<String, Object>{
                        'name'     => templateName,
                        'language' => new Map<String, Object>{
                            'code' => languageCode
                        }
                    };
 
List<Object> components = new List<Object>();

if (
    String.isNotBlank(headerType) &&
    !headerType.equalsIgnoreCase('None') &&
    String.isNotBlank(mediaUrl)
) {
    String normalizedHeaderType = headerType.toLowerCase();

    Map<String, Object> mediaObj = new Map<String, Object>{
        'link' => mediaUrl
    };

    components.add(
        new Map<String, Object>{
            'type' => 'header',
            'parameters' => new List<Object>{
                new Map<String, Object>{
                    'type' => normalizedHeaderType,
                    normalizedHeaderType => mediaObj
                }
            }
        }
    );
}

// Body Component
if (!parameters.isEmpty()) {

    components.add(
        new Map<String,Object>{
            'type' => 'body',
            'parameters' => parameters
        }
    );
}

if (!components.isEmpty()) {
    template.put('components', components);
}
 
                Map<String, Object> payload =
                    new Map<String, Object>{
                        'messaging_product' => 'whatsapp',
                        'recipient_type'    => 'individual',
                        'to'                => formatted,
                        'type'              => 'template',
                        'template'          => template
                    };
 
                // ── Send ──────────────────────────────────────────────
                HttpRequest req = new HttpRequest();
                req.setEndpoint(
                    'callout:Meta_Graph_API/v25.0/'
                    + cfg.Phone_Number_Id__c + '/messages'
                );
                req.setMethod('POST');
                req.setHeader('Content-Type', 'application/json');
                req.setBody(JSON.serialize(payload));
                req.setTimeout(15000);
 
                HttpResponse res  = new Http().send(req);
                String      wamid  = '';
                String      status = 'Failed';
                String      respBody = res.getBody();
 
                if (res.getStatusCode() == 200) {
                    Map<String, Object> respMap =
                        (Map<String, Object>)
                        JSON.deserializeUntyped(respBody);
                    if (respMap.containsKey('messages')) {
                        List<Object> msgs =
                            (List<Object>) respMap.get('messages');
                        if (!msgs.isEmpty()) {
                            wamid  = String.valueOf(
                                ((Map<String,Object>)msgs[0]).get('id'));
                            status = 'Sent';
                            successCount++;
                            sentMbrIds.add(mbr.Id);
                        }
                    }
                } else {
                    failCount++;
                }
 
                // ── Build message record ──────────────────────────────
                // ── Build message record ──────────────────────────────
                String msgBody = !tplList.isEmpty() && String.isNotBlank(tplList[0].Preview_Text__c)
                               ? tplList[0].Preview_Text__c
                               : '[Campaign] ' + templateName;

                WhatsApp_Message__c msg = new WhatsApp_Message__c(
                    Name            = templateName.left(80),
                    Message_Body__c = msgBody,
                    Message_Type__c        = 'Outbound',
                    Media_Type__c =
    String.isNotBlank(headerType)
        ? headerType.toLowerCase()
        : 'template',
                    Status__c              = status,
                    Timestamp__c           = System.now(),
                    To_Number__c           = formatted,
                    From_Number__c         = cfg.Business_Phone_Number__c,
                    WhatsApp_Message_Id__c = wamid,
                    WhatsApp_Response__c   = respBody.left(5000)
                );
 
                if      (linkedField == 'Lead')
                    msg.Lead__c    = linkedId;
                else if (linkedField == 'Contact')
                    msg.Contact__c = linkedId;
 
                toInsert.add(msg);
 
            } catch (Exception e) {
                failCount++;
                System.debug('Campaign batch error for member '
                    + mbr.Id + ': ' + e.getMessage());
            }
        }
 
        // ── DML ───────────────────────────────────────────────────────
        if (!toInsert.isEmpty()) insert toInsert;
 
        // ── Update sent Campaign Members status ───────────────────────
        if (!sentMbrIds.isEmpty()) {
            List<CampaignMember> updates = new List<CampaignMember>();
            for (Id mbrId : sentMbrIds) {
                updates.add(new CampaignMember(
                    Id     = mbrId,
                    Status = 'Sent'
                ));
            }
            update updates;
        }
    }
 
    public void finish(Database.BatchableContext bc) {
        System.debug('WhatsApp Campaign Batch complete. '
            + 'Success: ' + successCount
            + ' | Failed: ' + failCount);
 
        // ── Update Campaign with results ──────────────────────────────
        try {
            Campaign c = [
                SELECT Id FROM Campaign
                WHERE Id = :campaignId LIMIT 1
            ];
            // You can add custom fields to Campaign to track results
            // e.g. WhatsApp_Sent__c, WhatsApp_Failed__c
            // update c;
        } catch (Exception e) {
            System.debug('Campaign update error: ' + e.getMessage());
        }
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