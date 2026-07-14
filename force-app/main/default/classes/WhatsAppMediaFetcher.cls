/**
 * Author: Bhargav
 * Purpose: Queueable Apex class that fetches WhatsApp media files from Meta WhatsApp API and stores them in Salesforce Files.
 * Handles media retrieval, file download, ContentVersion creation, message record updates, and error handling during API processing.
 */
public class WhatsAppMediaFetcher implements Queueable, Database.AllowsCallouts {

    private Id     messageRecordId;
    private String mediaId;
    private String mediaType;

    public WhatsAppMediaFetcher(Id messageRecordId, String mediaId, String mediaType) {
        this.messageRecordId = messageRecordId;
        this.mediaId         = mediaId;
        this.mediaType       = mediaType;
    }

    public static void fetchAsync(Id messageRecordId, String mediaId, String mediaType) {
        System.enqueueJob(new WhatsAppMediaFetcher(messageRecordId, mediaId, mediaType));
    }

public void execute(QueueableContext ctx) {
    String errorDetail = '';
    try {
        WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');
        String token = cfg.Access_Token__c;

        if (String.isBlank(token)) {
            updateError('Access_Token__c is blank in WhatsApp_Config__mdt');
            return;
        }

        // ── Step 1: Get media metadata ────────────────────────────────
        HttpRequest metaReq = new HttpRequest();
        metaReq.setEndpoint('https://graph.facebook.com/v25.0/' + mediaId);
        metaReq.setMethod('GET');
        metaReq.setHeader('Authorization', 'Bearer ' + token);
        metaReq.setTimeout(10000);

        HttpResponse metaRes = new Http().send(metaReq);
        errorDetail = 'Step1 status: ' + metaRes.getStatusCode()
                    + ' body: ' + metaRes.getBody();

        if (metaRes.getStatusCode() != 200) {
            updateError(errorDetail); return;
        }

        Map<String, Object> metaBody =
            (Map<String, Object>) JSON.deserializeUntyped(metaRes.getBody());
        String downloadUrl = String.valueOf(metaBody.get('url'));
        String mimeType    = String.valueOf(metaBody.get('mime_type'));
        errorDetail = 'Step1 OK — mime: ' + mimeType + ' url: ' + downloadUrl;

        // ── Step 2: Download file bytes ───────────────────────────────
        HttpRequest fileReq = new HttpRequest();
        fileReq.setEndpoint(downloadUrl);
        fileReq.setMethod('GET');
        fileReq.setHeader('Authorization', 'Bearer ' + token);
        fileReq.setTimeout(60000);

        HttpResponse fileRes = new Http().send(fileReq);
        errorDetail = 'Step2 status: ' + fileRes.getStatusCode()
                    + ' Content-Type: ' + fileRes.getHeader('Content-Type');

        if (fileRes.getStatusCode() != 200) {
            updateError('Step2 failed: ' + fileRes.getStatusCode()
                      + ' body: ' + fileRes.getBody());
            return;
        }

        // Validate it's actually binary — not a JSON error response
        String contentType = fileRes.getHeader('Content-Type');
        if (String.isBlank(contentType) || contentType.contains('application/json')) {
            updateError('Step2 returned JSON not file bytes. Content-Type: '
                      + contentType + ' Body: ' + fileRes.getBody());
            return;
        }

        Blob fileBlob = fileRes.getBodyAsBlob();

        // Sanity check — valid image should be at least 1KB
        if (fileBlob.size() < 1024) {
            updateError('Blob too small (' + fileBlob.size()
                      + ' bytes) — likely error response: ' + fileRes.getBody());
            return;
        }

        errorDetail = 'Step2 OK — blob size: ' + fileBlob.size();

        // ── Step 3: Store as Salesforce File ──────────────────────────
        String fileName = buildFileName(mediaType, mimeType);
        ContentVersion cv = new ContentVersion(
            Title                  = fileName,
            PathOnClient           = fileName,
            VersionData            = fileBlob,
            FirstPublishLocationId = messageRecordId
        );
        insert cv;
        errorDetail = 'Step3 OK — ContentVersion: ' + cv.Id;

        // ── Step 4: Update message record ─────────────────────────────
        update new WhatsApp_Message__c(
            Id           = messageRecordId,
            Media_Url__c = downloadUrl
        );

    } catch (Exception e) {
        updateError('EXCEPTION at [' + errorDetail + ']: '
            + e.getMessage() + ' | ' + e.getStackTraceString());
    }
}

    private void updateError(String msg) {
        System.debug('WhatsAppMediaFetcher: ' + msg);
        update new WhatsApp_Message__c(
            Id               = messageRecordId,
            Error_Message__c = msg.left(1000)
        );
    }

    private String buildFileName(String mType, String mimeType) {
        String ext = 'bin';
        if (String.isNotBlank(mimeType) && mimeType.contains('/')) {
            ext = mimeType.substringAfter('/');
            ext = ext.replace('jpeg', 'jpg').replace('mpeg', 'mp3');
        }
        return 'WhatsApp_' + mType + '_' + Datetime.now().format('yyyyMMdd_HHmmss') + '.' + ext;
    }
}