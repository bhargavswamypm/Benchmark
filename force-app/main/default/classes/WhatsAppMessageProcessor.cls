/**
 * Author: Bhargav
 * Purpose: Queueable Apex class that processes incoming WhatsApp webhook messages and message status updates.
 * Handles message parsing, media processing, Lead/Contact identification, automatic Lead creation, WhatsApp message storage, status tracking, and user notifications.
 */
public class WhatsAppMessageProcessor implements Queueable {

    public class WebhookPayload {
        public List<Entry> entry;
    }

    public class Entry {
        public List<Change> changes;
    }

    public class Change {
        public ChangeValue value;
    }

    public class ContactProfile {
        public String name;
    }

    public class ContactInfo {
        public String         wa_id;
        public ContactProfile profile;
    }

    public class ChangeValue {
        public List<Message>       messages;
        public List<MessageStatus> statuses;
        public List<ContactInfo>   contacts;
    }

    public class Message {
        public String            id;
        public String            from_x;
        public String            type;
        public Long              timestamp;
        public TextBody          text;
        public MediaObject       image;
        public MediaObject       document;
        public MediaObject       video;
        public MediaObject       audio;
        public MediaObject       sticker;
        public LocationObject    location;
        public ReactionObject    reaction;
        public InteractiveObject interactive;
        public ButtonObject      button;  
    }

    public class TextBody {
        public String body;
    }

    public class MediaObject {
        public String id;
        public String mime_type;
        public String filename;
        public String caption;
    }
    
    public class ButtonObject {
    public String text;
    public String payload;
	}

    public class LocationObject {
        public Decimal latitude;
        public Decimal longitude;
        public String  name;
        public String  address;
    }

    public class ReactionObject {
        public String message_id;
        public String emoji;
    }

    public class InteractiveObject {
        public String      type;
        public ButtonReply button_reply;
        public ListReply   list_reply;
    }

    public class ButtonReply {
        public String id;
        public String title;
    }

    public class ListReply {
        public String id;
        public String title;
        public String description;
    }

    public class MessageStatus {
        public String            id;
        public String            status;
        public List<StatusError> errors;
    }

    public class StatusError {
        public Integer code;
        public String  title;
        public String  message;
    }

    private String jsonBody;

    public WhatsAppMessageProcessor(String jsonBody) {
        this.jsonBody = jsonBody.replace('"from":', '"from_x":');
    }

    public void execute(QueueableContext ctx) {
        WebhookPayload payload;
        try {
            payload = (WebhookPayload) JSON.deserialize(jsonBody, WebhookPayload.class);
        } catch (Exception e) {
            System.debug('WhatsApp parse error: ' + e.getMessage());
            return;
        }

        if (payload == null || payload.entry == null) return;

        List<WhatsApp_Message__c> toInsert = new List<WhatsApp_Message__c>();
        List<WhatsApp_Message__c> toUpdate = new List<WhatsApp_Message__c>();

        for (Entry entry : payload.entry) {
            if (entry.changes == null) continue;
            for (Change change : entry.changes) {
                if (change.value == null) continue;

                if (change.value.messages != null) {
                    for (Message msg : change.value.messages) {
                        String profileName = null;

                        if (change.value.contacts != null &&
                            !change.value.contacts.isEmpty() &&
                            change.value.contacts[0].profile != null
                        ) {
                            profileName = change.value.contacts[0].profile.name;
                        }

                        WhatsApp_Message__c rec = buildInboundRecord(msg, profileName);
                        if (rec != null) toInsert.add(rec);
                    }
                }

                if (change.value.statuses != null) {
                    for (MessageStatus st : change.value.statuses) {
                        WhatsApp_Message__c rec = buildStatusUpdate(st);
                        if (rec != null) toUpdate.add(rec);
                    }
                }
            }
        }

if (!toInsert.isEmpty()) {
    insert toInsert;
    List<WhatsApp_Message__c> inserted = [
        SELECT Id, Media_Id__c, Media_Type__c, Message_Body__c,
               Lead__c, Contact__c,
               Lead__r.OwnerId, Contact__r.OwnerId
        FROM WhatsApp_Message__c
        WHERE Id IN :toInsert
    ];
    Set<Id> insertedIds = new Set<Id>();
    for (WhatsApp_Message__c rec : inserted) {
        insertedIds.add(rec.Id);
        if (String.isNotBlank(rec.Media_Id__c) && !Test.isRunningTest()) {
            WhatsAppMediaFetcher.fetchAsync(rec.Id, rec.Media_Id__c, rec.Media_Type__c);
        }
    }

    if (!insertedIds.isEmpty()) {
        sendCustomNotifications(insertedIds);
    }
}
        if (!toUpdate.isEmpty()) update toUpdate;
    }
 public static void sendCustomNotifications(Set<Id> messageIds) {
    if (messageIds == null || messageIds.isEmpty()) return;

   List<WhatsApp_Message__c> insertedMessages = [
    SELECT Id,
           Message_Body__c,
           Message_Type__c,
           Media_Type__c,
           Lead__c,
           Lead__r.FirstName,
           Lead__r.LastName,
           Lead__r.CreatedById,
           Lead__r.OwnerId,
           Contact__c,
           Contact__r.FirstName,
           Contact__r.LastName,
           Contact__r.CreatedById,
           Contact__r.OwnerId,
           Opportunity__c,
           Opportunity__r.CreatedById,
           Opportunity__r.OwnerId,
           Opportunity__r.IsClosed
        FROM WhatsApp_Message__c
        WHERE Id IN :messageIds
    ];
     
     

    CustomNotificationType notifType;
    try {
        notifType = [
            SELECT Id FROM CustomNotificationType
            WHERE developerName = 'WhatsApp_Notification'
            LIMIT 1
        ];
    } catch (Exception e) {
        System.debug('Custom Notification Type not found: ' + e.getMessage());
        return;
    }

    // Resolve target record (Lead/Contact/Opportunity) + chat suppression key + fallback creator per message
    Map<Id, Id> messageIdToTargetRecordId = new Map<Id, Id>();
    Map<Id, Id> messageIdToChatKeyId      = new Map<Id, Id>(); // Lead or Contact, for Active_Chat_Window__c
    Map<Id, Id> messageIdToFallbackUserId = new Map<Id, Id>(); // creator of Lead/Contact/Opp, used only if no chat history
    Map<Id, Id> messageIdToOwnerId        = new Map<Id, Id>(); // owner of Lead/Contact/Opp, always included as a recipient // creator of Lead/Contact/Opp, used only if no chat history
    Set<Id> allLeadIds    = new Set<Id>();
    Set<Id> allContactIds = new Set<Id>();

    for (WhatsApp_Message__c rec : insertedMessages) {

        Id targetRecordId;
        Id chatKeyId;
        Id fallbackUserId;

        Boolean hasContact = rec.Contact__c != null;
        Boolean hasOpp     = rec.Opportunity__c != null;
        Boolean oppOpen    = hasOpp && rec.Opportunity__r != null && rec.Opportunity__r.IsClosed == false;

Id ownerId;

        if (!hasContact && !hasOpp) {
            if (rec.Lead__c != null) {
                targetRecordId = rec.Lead__c;
                chatKeyId      = rec.Lead__c;
                fallbackUserId = rec.Lead__r.CreatedById;
                ownerId        = rec.Lead__r.OwnerId;
            }
        } else {
            if (oppOpen) {
                targetRecordId = rec.Opportunity__c;
                fallbackUserId = rec.Opportunity__r.CreatedById;
                ownerId        = rec.Opportunity__r.OwnerId;
            } else if (hasContact) {
                targetRecordId = rec.Contact__c;
                fallbackUserId = rec.Contact__r.CreatedById;
                ownerId        = rec.Contact__r.OwnerId;
            } else if (hasOpp) {
                targetRecordId = rec.Opportunity__c;
                fallbackUserId = rec.Opportunity__r.CreatedById;
                ownerId        = rec.Opportunity__r.OwnerId;
            }
            // Suppress using whichever record is actually the target, not always Contact
           chatKeyId = hasContact ? rec.Contact__c : null;
        }

        if (targetRecordId == null) continue;

        messageIdToTargetRecordId.put(rec.Id, targetRecordId);
        if (chatKeyId != null) messageIdToChatKeyId.put(rec.Id, chatKeyId);
        if (fallbackUserId != null) messageIdToFallbackUserId.put(rec.Id, fallbackUserId);
        if (ownerId != null) messageIdToOwnerId.put(rec.Id, ownerId);

        if (rec.Lead__c != null)    allLeadIds.add(rec.Lead__c);
        if (rec.Contact__c != null) allContactIds.add(rec.Contact__c);
    }

    if (messageIdToTargetRecordId.isEmpty()) return;

    // Find everyone who has ever sent an Outbound message tied to these same Leads/Contacts
    Map<Id, Set<Id>> leadIdToPastSenders    = new Map<Id, Set<Id>>();
    Map<Id, Set<Id>> contactIdToPastSenders = new Map<Id, Set<Id>>();

    if (!allLeadIds.isEmpty() || !allContactIds.isEmpty()) {
        List<WhatsApp_Message__c> priorOutbound = [
            SELECT Lead__c, Contact__c, CreatedById
            FROM WhatsApp_Message__c
            WHERE Message_Type__c = 'Outbound'
            AND (Lead__c IN :allLeadIds OR Contact__c IN :allContactIds)
        ];
        for (WhatsApp_Message__c past : priorOutbound) {
            if (past.Lead__c != null) {
                if (!leadIdToPastSenders.containsKey(past.Lead__c)) {
                    leadIdToPastSenders.put(past.Lead__c, new Set<Id>());
                }
                leadIdToPastSenders.get(past.Lead__c).add(past.CreatedById);
            }
            if (past.Contact__c != null) {
                if (!contactIdToPastSenders.containsKey(past.Contact__c)) {
                    contactIdToPastSenders.put(past.Contact__c, new Set<Id>());
                }
                contactIdToPastSenders.get(past.Contact__c).add(past.CreatedById);
            }
        }
    }

    // Build final recipient list per message: past senders, or fallback to record creator if none
    Map<Id, Set<Id>> messageIdToRecipients = new Map<Id, Set<Id>>();
    Set<Id> allRecipientUserIds = new Set<Id>();

    for (WhatsApp_Message__c rec : insertedMessages) {
        if (!messageIdToTargetRecordId.containsKey(rec.Id)) continue;

        Set<Id> recipients = new Set<Id>();
        if (rec.Lead__c != null && leadIdToPastSenders.containsKey(rec.Lead__c)) {
            recipients.addAll(leadIdToPastSenders.get(rec.Lead__c));
        }
        if (rec.Contact__c != null && contactIdToPastSenders.containsKey(rec.Contact__c)) {
            recipients.addAll(contactIdToPastSenders.get(rec.Contact__c));
        }

        if (messageIdToOwnerId.containsKey(rec.Id)) {
            recipients.add(messageIdToOwnerId.get(rec.Id));
        }

        if (recipients.isEmpty() && messageIdToFallbackUserId.containsKey(rec.Id)) {
            recipients.add(messageIdToFallbackUserId.get(rec.Id));
        }

        if (!recipients.isEmpty()) {
            messageIdToRecipients.put(rec.Id, recipients);
            allRecipientUserIds.addAll(recipients);
        }
    }

    if (messageIdToRecipients.isEmpty()) return;

    // Active chat suppression — per user, per record
    Set<String> activeKeys = new Set<String>();
    if (!allRecipientUserIds.isEmpty() && (!allContactIds.isEmpty() || !allLeadIds.isEmpty())) {
        List<Active_Chat_Window__c> activeChats = [
            SELECT User__c, Contact__c, Lead__c
            FROM Active_Chat_Window__c
            WHERE Active__c = true
            AND User__c IN :allRecipientUserIds
            AND (Contact__c IN :allContactIds OR Lead__c IN :allLeadIds)
        ];
        for (Active_Chat_Window__c chat : activeChats) {
            if (chat.Contact__c != null) activeKeys.add(chat.User__c + '-' + chat.Contact__c);
            if (chat.Lead__c    != null) activeKeys.add(chat.User__c + '-' + chat.Lead__c);
        }
    }

    for (WhatsApp_Message__c rec : insertedMessages) {
        Id targetRecordId = messageIdToTargetRecordId.get(rec.Id);
        Set<Id> recipients = messageIdToRecipients.get(rec.Id);
        if (targetRecordId == null || recipients == null || recipients.isEmpty()) continue;

        Id chatKeyId = messageIdToChatKeyId.get(rec.Id);

        Set<String> finalRecipientIds = new Set<String>();
        for (Id userId : recipients) {
            if (chatKeyId != null && activeKeys.contains(userId + '-' + chatKeyId)) {
                continue; // this user already has the chat open — skip them only
            }
            finalRecipientIds.add(userId);
        }

        if (finalRecipientIds.isEmpty()) continue;
        
        String customerName = '';

if (rec.Contact__c != null && rec.Contact__r != null) {
    customerName =
        String.join(
            new List<String>{
                rec.Contact__r.FirstName,
                rec.Contact__r.LastName
            },
            ' '
        ).trim();
}
else if (rec.Lead__c != null && rec.Lead__r != null) {
    customerName =
        String.join(
            new List<String>{
                rec.Lead__r.FirstName,
                rec.Lead__r.LastName
            },
            ' '
        ).trim();
}

if (String.isBlank(customerName)) {
    customerName = 'Unknown';
}
    
        Messaging.CustomNotification notification = new Messaging.CustomNotification();
		notification.setTitle('WhatsApp • ' + customerName);
        
String body = rec.Message_Body__c;

if (String.isBlank(body) && String.isNotBlank(rec.Media_Type__c)) {
    switch on rec.Media_Type__c {
        when 'image' {
            body = '📷 Image';
        }
        when 'video' {
            body = '🎥 Video';
        }
        when 'audio' {
            body = '🎵 Audio';
        }
        when 'document' {
            body = '📄 Document';
        }
        when 'sticker' {
            body = '😊 Sticker';
        }
        when 'location' {
            body = '📍 Location';
        }
        when else {
            body = rec.Media_Type__c;
        }
    }
}else if(String.isBlank(body) && String.isBlank(rec.Media_Type__c)){
    body = 'New WhatsApp Message';
}

notification.setBody(body.abbreviate(120));

        notification.setNotificationTypeId(notifType.Id);
        notification.setTargetId(targetRecordId);

        try {
            notification.send(finalRecipientIds);
        } catch (Exception e) {
            System.debug('Failed to send custom notification for ' + rec.Id + ': ' + e.getMessage());
        }
    }
}
    private WhatsApp_Message__c buildInboundRecord(
        Message msg,
        String  profileName
    ) {
        List<WhatsApp_Message__c> existing = [
            SELECT Id FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = :msg.id LIMIT 1
        ];
        if (!existing.isEmpty()) return null;

        String msgBody = '';
        String mediaId = '';

        // ── Reaction — update existing message, don't create new ─────
        if (msg.type == 'reaction' && msg.reaction != null) {
            List<WhatsApp_Message__c> original = [
                SELECT Id FROM WhatsApp_Message__c
                WHERE WhatsApp_Message_Id__c = :msg.reaction.message_id
                LIMIT 1
            ];
            if (!original.isEmpty()) {
                update new WhatsApp_Message__c(
                    Id          = original[0].Id,
                    Reaction__c = msg.reaction.emoji
                );
            }
            return null;
        }

        // ── Message body resolution ───────────────────────────────────
        if (msg.type == 'text' && msg.text != null) {
            msgBody = msg.text.body;

        } else if (msg.type == 'image' && msg.image != null) {
            mediaId = msg.image.id;
            msgBody = String.isNotBlank(msg.image.caption) ? msg.image.caption : '';

        } else if (msg.type == 'video' && msg.video != null) {
            mediaId = msg.video.id;
            msgBody = String.isNotBlank(msg.video.caption) ? msg.video.caption : '';

        } else if (msg.type == 'document' && msg.document != null) {
            mediaId = msg.document.id;
            msgBody = String.isNotBlank(msg.document.caption)
                      ? msg.document.caption
                      : (msg.document.filename != null ? msg.document.filename : '');

        } else if (msg.type == 'audio' && msg.audio != null) {
            mediaId = msg.audio.id;
            msgBody = '';

        } else if (msg.type == 'sticker' && msg.sticker != null) {
            mediaId = msg.sticker.id;
            msgBody = '';

        } 
        
 else if (msg.type == 'button') {
    msgBody = '📲 ' + (msg.button != null && String.isNotBlank(msg.button.text)
                       ? msg.button.text
                       : '[Button]');

}           else if (msg.type == 'location' && msg.location != null) {
            msgBody = '[Location] Lat: ' + msg.location.latitude
                    + ' Lng: '  + msg.location.longitude
                    + (msg.location.name    != null ? ' — ' + msg.location.name    : '')
                    + (msg.location.address != null ? ', '  + msg.location.address : '');

        } else if (msg.type == 'interactive' && msg.interactive != null) {
            String iType = msg.interactive.type;

            if (iType == 'button_reply' && msg.interactive.button_reply != null) {
                msgBody = '📲 ' + msg.interactive.button_reply.title;

            } else if (iType == 'list_reply' && msg.interactive.list_reply != null) {
                msgBody = '📋 ' + msg.interactive.list_reply.title;
                if (String.isNotBlank(msg.interactive.list_reply.description)) {
                    msgBody += ' — ' + msg.interactive.list_reply.description;
                }

            } else {
                msgBody = '[Interactive: ' + iType + ']';
            }

        } else {
            msgBody = '[' + msg.type + ']';
        }

        // ── Phone + record lookup ─────────────────────────────────────
        String phone     = normalizePhone(msg.from_x);
        Id     leadId    = findLead(phone);
        Id     contactId = findContact(phone);
        Id     oppId     = (contactId != null) ? findOpportunity(contactId) : null;

        // ── Auto-create Lead if no match found ────────────────────────
        if (leadId == null && contactId == null) {
            String customerName = String.isNotBlank(profileName)
                ? profileName
                : 'Fresh Lead - ' + phone;

            Lead l = new Lead(
                LastName   = customerName,
                Company    = 'WhatsApp Lead',
                Phone      = phone,
                Status     = 'New',
                LeadSource = 'WhatsApp',
				Type__c='FIT'
            );
            insert l;
            leadId = l.Id;
        }

        WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');

        String nameVal = String.isNotBlank(msgBody)
            ? (msgBody.length() > 80 ? msgBody.substring(0, 80) : msgBody)
            : 'Media Message';

        return new WhatsApp_Message__c(
            WhatsApp_Message_Id__c = msg.id,
            Name                   = nameVal,
            Message_Body__c        = msgBody,
            Message_Type__c        = 'Inbound',
            Media_Type__c          = msg.type,
            Media_Id__c            = mediaId,
            Status__c              = 'Delivered',
            Timestamp__c           = DateTime.newInstance(msg.timestamp * 1000),
            From_Number__c         = phone,
            To_Number__c           = cfg.Business_Phone_Number__c,
            Lead__c                = leadId,
            Contact__c             = contactId,
            Opportunity__c         = oppId
        );
    }

    private WhatsApp_Message__c buildStatusUpdate(MessageStatus st) {
        List<WhatsApp_Message__c> msgs = [
            SELECT Id FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = :st.id LIMIT 1
        ];
        if (msgs.isEmpty()) return null;

        String sfStatus = st.status == 'read'      ? 'Read'
                        : st.status == 'delivered' ? 'Delivered'
                        : st.status == 'sent'      ? 'Sent'
                        :                           'Failed';

        String errorMessage = '';
        if (st.status == 'failed' && st.errors != null && !st.errors.isEmpty()) {
            StatusError err = st.errors[0];
            errorMessage = 'Code=' + err.code
                         + ' Title=' + err.title
                         + ' Message=' + err.message;
        }

        return new WhatsApp_Message__c(
            Id               = msgs[0].Id,
            Status__c        = sfStatus,
            Error_Message__c = errorMessage
        );
    }

    private Id findLead(String phone) {
        phone = normalizePhone(phone);
        List<Lead> leads = [
            SELECT Id FROM Lead
            WHERE Phone = :phone
            AND IsConverted = false
            LIMIT 1
        ];
        return leads.isEmpty() ? null : leads[0].Id;
    }

    private Id findContact(String phone) {
        phone = normalizePhone(phone);
        List<Contact> contacts = [
            SELECT Id FROM Contact
            WHERE Phone = :phone
            LIMIT 1
        ];
        return contacts.isEmpty() ? null : contacts[0].Id;
    }

    private Id findOpportunity(Id contactId) {
        List<OpportunityContactRole> roles = [
            SELECT OpportunityId FROM OpportunityContactRole
            WHERE ContactId = :contactId
            AND IsPrimary = true
            AND Opportunity.IsClosed = false
            ORDER BY Opportunity.LastModifiedDate DESC LIMIT 1
        ];
        return roles.isEmpty() ? null : roles[0].OpportunityId;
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