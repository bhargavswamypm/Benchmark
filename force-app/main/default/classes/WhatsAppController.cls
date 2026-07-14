/**
 * Author: Bhargav
 * Purpose: Controller class that manages WhatsApp communication functionality in Salesforce.
 * Handles fetching chat history, sending text/media/template messages, file management, WhatsApp template retrieval, campaign search, and integration with Meta WhatsApp API.
 */
public with sharing class WhatsAppController {

    @AuraEnabled(cacheable=false)
    public static Map<String, Object> getMessages(String recordId) {
        Map<String, Object> result        = new Map<String, Object>();
        List<Map<String, Object>> msgList = new List<Map<String, Object>>();
        String phoneNumber = '';

        try {
            Id recId = Id.valueOf(recordId);
            String objectType = recId.getSObjectType().getDescribe().getName();

Id contactId;

if (objectType == 'Lead') {

    Lead l = [
        SELECT Phone
        FROM Lead
        WHERE Id = :recordId
        LIMIT 1
    ];

    phoneNumber = l.Phone;

}
else if (objectType == 'Opportunity') {

    Opportunity opp = [
        SELECT ContactId
        FROM Opportunity
        WHERE Id = :recordId
        LIMIT 1
    ];

    contactId = opp.ContactId;

    if (contactId != null) {

        Contact c = [
            SELECT Phone
            FROM Contact
            WHERE Id = :contactId
            LIMIT 1
        ];

        phoneNumber = c.Phone;
    }

}
else if (objectType == 'Contact') {

    contactId = recordId;

    Contact c = [
        SELECT Phone
        FROM Contact
        WHERE Id = :recordId
        LIMIT 1
    ];

    phoneNumber = c.Phone;

}

/*    else if (objectType == 'Account') {

    Account acc = [
        SELECT IsPersonAccount,
               PersonContactId,
               Phone
        FROM Account
        WHERE Id = :recordId
        LIMIT 1
    ];

    if (acc.IsPersonAccount) {

        contactId =
            acc.PersonContactId;

        phoneNumber =
            acc.Phone;
    }
}*/


List<WhatsApp_Message__c> messages;

if (objectType == 'Lead') {

    messages = [
        SELECT Id,
               Message_Body__c,
               Message_Type__c,
               Status__c,
               Timestamp__c,
               Error_Message__c,
               Media_Type__c,
               Media_Id__c
        FROM WhatsApp_Message__c
        WHERE Lead__c = :recordId
        ORDER BY Timestamp__c ASC
        LIMIT 200
    ];

}
else {

    messages = [
        SELECT Id,
               Message_Body__c,
               Message_Type__c,
               Status__c,
               Timestamp__c,
               Error_Message__c,
               Media_Type__c,
               Media_Id__c
        FROM WhatsApp_Message__c
        WHERE Contact__c = :contactId
        ORDER BY Timestamp__c ASC
        LIMIT 200
    ];
}


            // For each message get linked files if any
            Set<Id> msgIds = new Map<Id, WhatsApp_Message__c>(messages).keySet();
            Map<Id, List<Map<String,String>>> filesByMsg = getLinkedFiles(msgIds);

            for (WhatsApp_Message__c msg : messages) {
                Map<String, Object> m = new Map<String, Object>();
                m.put('id',        msg.Id);
                m.put('body',      msg.Message_Body__c);
                m.put('type',      msg.Message_Type__c);
                m.put('status',    msg.Status__c);
                m.put('timestamp', msg.Timestamp__c);
                m.put('mediaType', msg.Media_Type__c);
                m.put('mediaId',   msg.Media_Id__c);
                m.put('files',     filesByMsg.containsKey(msg.Id)
                                   ? filesByMsg.get(msg.Id)
                                   : new List<Map<String,String>>());
                msgList.add(m);
            }

            result.put('messages',    msgList);
            result.put('phoneNumber', phoneNumber);
            result.put('objectType',  objectType);

        } catch (Exception e) {
            throw new AuraHandledException('getMessages error: ' + e.getMessage());
        }

        return result;
    }

private static Map<Id, List<Map<String,String>>> getLinkedFiles(Set<Id> recordIds) {
    Map<Id, List<Map<String,String>>> result = new Map<Id, List<Map<String,String>>>();

    List<ContentDocumentLink> links = [
        SELECT ContentDocumentId, LinkedEntityId,
               ContentDocument.Title,
               ContentDocument.FileType,
               ContentDocument.ContentSize,
               ContentDocument.LatestPublishedVersionId
        FROM ContentDocumentLink
        WHERE LinkedEntityId IN :recordIds
    ];

    for (ContentDocumentLink link : links) {
        Id msgId = link.LinkedEntityId;
        if (!result.containsKey(msgId)) {
            result.put(msgId, new List<Map<String,String>>());
        }

        String fileType = link.ContentDocument.FileType != null
            ? link.ContentDocument.FileType.toLowerCase() : '';

        Boolean isImage    = fileType == 'jpg' || fileType == 'jpeg'
                          || fileType == 'png' || fileType == 'gif'
                          || fileType == 'webp';
        Boolean isAudio    = fileType == 'mp3' || fileType == 'ogg'
                          || fileType == 'wav' || fileType == 'm4a'
                          || fileType == 'aac';
        Boolean isVideo    = fileType == 'mp4' || fileType == 'mov'
                          || fileType == 'avi' || fileType == 'mkv';
        Boolean isSticker  = fileType == 'webp';
        Boolean isDocument = !isImage && !isAudio && !isVideo && !isSticker;

        // Mime type for audio/video source element
        String mimeType = isAudio   ? 'audio/'  + fileType
                        : isVideo   ? 'video/'  + fileType
                        : isImage   ? 'image/'  + fileType
                        :             'application/octet-stream';

        // Direct download URL for streaming
        String versionId  = link.ContentDocument.LatestPublishedVersionId;
        String downloadUrl = '/sfc/servlet.shepherd/version/download/' + versionId;

        result.get(msgId).add(new Map<String,String>{
            'id'                => versionId,
            'contentDocumentId' => link.ContentDocumentId,
            'title'             => link.ContentDocument.Title,
            'fileType'          => fileType,
            'mimeType'          => mimeType,
            'isImage'           => String.valueOf(isImage && !isSticker),
            'isAudio'           => String.valueOf(isAudio),
            'isVideo'           => String.valueOf(isVideo),
            'isSticker'         => String.valueOf(isSticker),
            'isDocument'        => String.valueOf(isDocument),
            'downloadUrl'       => downloadUrl,
            'size'              => formatSize(link.ContentDocument.ContentSize)
        });
    }
    return result;
}

    private static String formatSize(Integer bytes) {
        if (bytes == null) return '';
        if (bytes < 1024)        return bytes + ' B';
        if (bytes < 1048576)     return (bytes / 1024) + ' KB';
        return (bytes / 1048576) + ' MB';
    }

@AuraEnabled
public static String saveFileToSalesforce(
    String fileName,
    String base64Data,
    String parentId,
    String contentType
) {
    try {

        ContentVersion cv = new ContentVersion(
            Title = fileName,
            PathOnClient = fileName,
            VersionData = EncodingUtil.base64Decode(base64Data)
        );

        insert cv;

        cv = [
            SELECT Id, ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
            LIMIT 1
        ];

        return cv.ContentDocumentId;

    } catch (Exception e) {

        throw new AuraHandledException(
            'saveFileToSalesforce error: ' +
            e.getMessage()
        );
    }
}


@AuraEnabled
public static void sendMessage(
    String recordId,
    String messageBody,
    String templateName,
    String mediaId,
    String attachmentName,
    String attachmentType,
    String contentDocumentId
) {
    try {

        Id recId = Id.valueOf(recordId);

        String objectType =
            recId.getSObjectType()
                 .getDescribe()
                 .getName();

        String toNumber = '';

if (objectType == 'Lead') {

    Lead l = [
        SELECT Phone
        FROM Lead
        WHERE Id = :recordId
        LIMIT 1
    ];

    toNumber = l.Phone;

}
else if (objectType == 'Opportunity') {

    Opportunity opp = [
        SELECT ContactId
        FROM Opportunity
        WHERE Id = :recordId
        LIMIT 1
    ];

    if (opp.ContactId != null) {

        Contact c = [
            SELECT Phone
            FROM Contact
            WHERE Id = :opp.ContactId
            LIMIT 1
        ];

        toNumber = c.Phone;
    }

}
else if (objectType == 'Contact') {

    Contact c = [
        SELECT Phone
        FROM Contact
        WHERE Id = :recordId
        LIMIT 1
    ];

    toNumber = c.Phone;

}
/*else if (objectType == 'Account') {

    Account acc = [
        SELECT IsPersonAccount,
               Phone
        FROM Account
        WHERE Id = :recordId
        LIMIT 1
    ];

    if (acc.IsPersonAccount) {

        toNumber = acc.Phone;
    }
}*/

        if (String.isBlank(toNumber)) {

            throw new AuraHandledException(
                'No phone number found for this record.'
            );
        }

        String formatted =
            toNumber.startsWith('+')
            ? toNumber.replaceAll('[^0-9+]', '')
            : '+' + toNumber.replaceAll('[^0-9]', '');

        WhatsApp_Config__mdt cfg =
            WhatsApp_Config__mdt.getInstance('Default');

        String metaMediaType =
            resolveMetaMediaType(attachmentType);

        WhatsApp_Message__c msg =
            new WhatsApp_Message__c(

Name = String.isNotBlank(messageBody)
    ? (
        messageBody.length() > 80
        ? messageBody.substring(0, 80)
        : messageBody
      )
    : attachmentName,

                Message_Body__c =
                    String.isNotBlank(messageBody)
                    ? messageBody
                    : attachmentName,

                Message_Type__c = 'Outbound',
                Status__c = 'Pending',
                Timestamp__c = System.now(),
                To_Number__c = formatted,
                From_Number__c =
                    cfg.Business_Phone_Number__c,

                Media_Type__c =
                    String.isNotBlank(mediaId)
                    ? metaMediaType
                    : 'text',

                Media_Id__c = mediaId
            );


if (objectType == 'Lead') {

    msg.Lead__c = recordId;

}
else if (objectType == 'Opportunity') {

    Opportunity opp = [
        SELECT ContactId
        FROM Opportunity
        WHERE Id = :recordId
        LIMIT 1
    ];

    msg.Contact__c =
        opp.ContactId;

}
else if (objectType == 'Contact') {

    msg.Contact__c =
        recordId;

}
/*else if (objectType == 'Account') {

    Account acc = [
        SELECT PersonContactId,
               IsPersonAccount
        FROM Account
        WHERE Id = :recordId
        LIMIT 1
    ];

    if (acc.IsPersonAccount) {

        msg.Contact__c =
            acc.PersonContactId;
    }
}*/



        insert msg;

        // LINK FILE TO MESSAGE
        if (String.isNotBlank(contentDocumentId)) {

            insert new ContentDocumentLink(
                ContentDocumentId = contentDocumentId,
                LinkedEntityId = msg.Id,
                ShareType = 'V'
            );
        }

        // SEND MEDIA
        if (String.isNotBlank(mediaId)) {

            WhatsAppAttachmentSender.sendAsync(
                msg.Id,
                formatted,
                messageBody,
                attachmentName,
                attachmentType,
                metaMediaType,
                mediaId,
                cfg.Phone_Number_Id__c
            );

        }
        // SEND TEXT
        else if (String.isBlank(templateName)) {

            WhatsAppSender.sendAsync(
                msg.Id,
                formatted,
                messageBody,
                cfg.Phone_Number_Id__c
            );

        }
        // SEND TEMPLATE
        else {

            String languageCode = 'en_US';
            String headertype = null;
            String mediaUrl = null;

            List<WhatsApp_Template__mdt> tplList = [
                SELECT Language_Code__c,Variable_Exists__c,Media_URL__c,Header_type__c
                FROM WhatsApp_Template__mdt
                WHERE Template_Name__c = :templateName
                LIMIT 1
            ];

            if (
                !tplList.isEmpty() &&
                String.isNotBlank(
                    tplList[0].Language_Code__c
                )
            ) {
                languageCode =
                    tplList[0].Language_Code__c;
            }
            
             if (
                !tplList.isEmpty() &&
                String.isNotBlank(
                    tplList[0].Header_type__c
                )
            ) {
                headertype =
                    tplList[0].Header_type__c;
            }
            
                if (
                !tplList.isEmpty() &&
                String.isNotBlank(
                    tplList[0].Media_URL__c
                )
            ) {
                mediaUrl =
                    tplList[0].Media_URL__c;
            }
            

            WhatsAppTemplateSender.sendAsync(
                msg.Id,
                formatted,
                templateName,
                languageCode,
                cfg.Phone_Number_Id__c,
                tplList[0].Variable_Exists__c,
                msg.Lead__c != null ? msg.Lead__c : msg.Contact__c,
                headertype,
                mediaUrl
            );
        }

    } catch (Exception e) {

        throw new AuraHandledException(
            'sendMessage error: ' +
            e.getMessage()
        );
    }
}


private static String resolveMetaMediaType(String mimeType) {
    if (String.isBlank(mimeType))      return 'document';
    if (mimeType.startsWith('image/')) return 'image';
    if (mimeType.startsWith('video/')) return 'video';
    if (mimeType.startsWith('audio/')) return 'audio';
    return 'document';
}

    @AuraEnabled(cacheable=true)
    public static List<Map<String, String>> getTemplates() {
        List<Map<String, String>> result = new List<Map<String, String>>();
        for (WhatsApp_Template__mdt tpl : [
            SELECT Label, Template_Name__c, Preview_Text__c, Language_Code__c
            FROM WhatsApp_Template__mdt
            WHERE Is_Active__c = true
            ORDER BY Label ASC
        ]) {
            result.add(new Map<String, String>{
                'value'    => tpl.Template_Name__c,
                'label'    => tpl.Label,
                'preview'  => tpl.Preview_Text__c,
                'language' => tpl.Language_Code__c
            });
        }
        return result;
    }
    
    @AuraEnabled(cacheable=false)
public static Map<String, String> getUploadConfig() {
    WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');
    return new Map<String, String>{
        'token'         => cfg.Access_Token__c,
        'phoneNumberId' => cfg.Phone_Number_Id__c
    };
}
@AuraEnabled
public static String getAccessToken() {
    WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');
    return cfg.Access_Token__c + '|' + cfg.Phone_Number_Id__c;
}



@AuraEnabled
public static void deleteMessagesForMe(
    List<Id> messageIds
) {

    delete [
        SELECT Id
        FROM WhatsApp_Message__c
        WHERE Id IN :messageIds
    ];
}
    @AuraEnabled(cacheable=true)
public static List<Campaign> searchCampaigns(String searchTerm) {
    String likeQuery = '%' + searchTerm + '%';
    return [
        SELECT Id, Name
        FROM Campaign
        WHERE Name LIKE :likeQuery
        ORDER BY Name
        LIMIT 10
    ];
}


}