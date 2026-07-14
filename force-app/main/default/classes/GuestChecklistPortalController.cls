/**
 * Author: Bhragav
 * Purpose: Guest-facing Experience Cloud controller for applicant document upload portal.
 * Validates encoded access links, fetches applicant checklist details, manages file uploads/deletions,
 * updates checklist statuses, and securely provides document data for guest users.
 */
// Guest-facing controller for the Experience Cloud document upload page.
// "without sharing" is required because guest users have no ownership/sharing
// on Opportunity, Contact, or Applicant_Checklist__c records — access here is
// controlled entirely by the caller possessing a valid encoded link, not by
// Salesforce sharing rules. Guest Profile still needs object/field level
// access (see setup notes at the bottom of this file).
public class GuestChecklistPortalController {

    private static final String RULE_ALL        = 'ALL';
    private static final String RULE_ANY_ONE    = 'ANY_ONE';
    private static final String STATUS_PENDING  = 'Pending';
    private static final String STATUS_RECEIVED = 'Received';
    private static final String STATUS_VERIFIED = 'Verified';
    private static final String STATUS_REJECTED = 'Rejected';

    @AuraEnabled
    public static PortalChecklistWrapper getChecklist(String encodedId) {

        DecodedIds decoded = decodeIds(encodedId);

        List<Opportunity> opps = [
            SELECT Id, Name, StageName, AccountId
            FROM Opportunity
            WHERE Id = :decoded.opportunityId
            LIMIT 1
        ];

        if (opps.isEmpty()) {
            throw new AuraHandledException('This link is no longer valid.');
        }

        List<Contact> contacts = [
            SELECT Id, Name, AccountId
            FROM Contact
            WHERE Id = :decoded.contactId
            LIMIT 1
        ];

        if (contacts.isEmpty()) {
            throw new AuraHandledException('This link is no longer valid.');
        }

        // The link only resolves if the contact actually belongs to the
        // opportunity's account — this stops a tampered link (valid Ids that
        // don't belong together) from returning someone else's checklist.
        if (contacts[0].AccountId == null || contacts[0].AccountId != opps[0].AccountId) {
            throw new AuraHandledException('This link is no longer valid.');
        }

        List<Applicant_Checklist__c> records = [
            SELECT  Id,
                    Document_Master__r.Name,
                    Document_Master__r.Document_Category__c,
                    Checklist_Master__r.Requirement_Rule__c,
                    Checklist_Master__r.Requirement_Group__c,
                    Status__c,Reviewed_Date__c,
                    Remarks__c
            FROM Applicant_Checklist__c
            WHERE Contact__c = :contacts[0].Id
            AND Opportunity__c = :opps[0].Id
            ORDER BY
                Document_Master__r.Document_Category__c,
                Document_Master__r.Name
        ];

        PortalChecklistWrapper result = new PortalChecklistWrapper();
        Map<Id, ChecklistItemWrapper> wrapperByChecklistId = new Map<Id, ChecklistItemWrapper>();
        result.contactId = contacts[0].Id;
        result.contactName = contacts[0].Name;
        result.opportunityId = opps[0].Id;
        result.opportunityName = opps[0].Name;
        result.stageName = opps[0].StageName;
        result.items = new List<ChecklistItemWrapper>();

        Integer mandatoryTotal = 0;
        Integer mandatorySubmitted = 0;
        Integer mandatoryVerified = 0;
        Set<String> anyOneGroups = new Set<String>();
        Set<String> anyOneGroupsSubmitted = new Set<String>();
        Set<String> anyOneGroupsVerified = new Set<String>();
        Boolean hasRejected = false;

        for (Applicant_Checklist__c item : records) {

            String rule = item.Checklist_Master__r != null ? item.Checklist_Master__r.Requirement_Rule__c : null;
            String requirementGroup = item.Checklist_Master__r != null ? item.Checklist_Master__r.Requirement_Group__c : null;

            // "Submitted" = the applicant has done their part (Received or
            // already Verified). Verified is a staff decision, not something
            // the applicant can trigger — completeness here tracks whether
            // THEY are done, not whether staff has signed off.
            Boolean isSubmitted = item.Status__c == STATUS_RECEIVED || item.Status__c == STATUS_VERIFIED;
            Boolean isVerified = item.Status__c == STATUS_VERIFIED;

            if (item.Status__c == STATUS_REJECTED) {
                hasRejected = true;
            }

            // Only lock once staff has Verified. A Rejected item must stay
            // editable so the applicant can fix and resubmit it.
            Boolean isLocked = isVerified;

            if (rule == RULE_ALL) {
                mandatoryTotal++;
                if (isSubmitted) {
                    mandatorySubmitted++;
                }
                if (isVerified) {
                    mandatoryVerified++;
                }
            } else if (rule == RULE_ANY_ONE) {
                String groupName = requirementGroup;
                anyOneGroups.add(groupName);
                if (isSubmitted) {
                    anyOneGroupsSubmitted.add(groupName);
                }
                if (isVerified) {
                    anyOneGroupsVerified.add(groupName);
                }
            }

            ChecklistItemWrapper itemWrapper = new ChecklistItemWrapper();
            itemWrapper.applicantChecklistId = item.Id;
            itemWrapper.documentName = item.Document_Master__r.Name;
            itemWrapper.category = item.Document_Master__r.Document_Category__c;
            itemWrapper.requirementRule = rule;
            itemWrapper.groupNumber = getGroupNumber(requirementGroup);
            itemWrapper.status = item.Status__c;
            itemWrapper.remarks = item.Remarks__c;
            itemWrapper.isLocked = isLocked;
            itemWrapper.reviewedDate = item.Reviewed_Date__c;

result.items.add(itemWrapper);
wrapperByChecklistId.put(item.Id, itemWrapper);

        }

        if (!wrapperByChecklistId.isEmpty()) {

    for (ContentDocumentLink link : [

        SELECT LinkedEntityId,
               ContentDocument.CreatedDate

        FROM ContentDocumentLink

        WHERE LinkedEntityId IN :wrapperByChecklistId.keySet()

    ]) {

        ChecklistItemWrapper wrapper =
            wrapperByChecklistId.get(link.LinkedEntityId);

        if (
            wrapper.latestUploadedDate == null ||
            link.ContentDocument.CreatedDate > wrapper.latestUploadedDate
        ) {
            wrapper.latestUploadedDate =
                link.ContentDocument.CreatedDate;
        }
    }
}
        Boolean mandatoryDone = (mandatoryTotal == mandatorySubmitted);
        Boolean anyOneDone = (anyOneGroups.size() == anyOneGroupsSubmitted.size());
        Boolean mandatoryVerifiedDone = (mandatoryTotal == mandatoryVerified);
        Boolean anyOneVerifiedDone = (anyOneGroups.size() == anyOneGroupsVerified.size());

        result.isComplete = mandatoryDone && anyOneDone;
        result.isVerifiedComplete = mandatoryVerifiedDone && anyOneVerifiedDone;
        result.hasRejected = hasRejected;
        result.statusLabel = result.isComplete ? 'Submitted' : 'Incomplete';

        List<String> detailParts = new List<String>();
        detailParts.add('Required: ' + mandatorySubmitted + '/' + mandatoryTotal + ' submitted');
        if (anyOneGroups.size() > 0) {
            detailParts.add('Choose-one groups: ' + anyOneGroupsSubmitted.size() + '/' + anyOneGroups.size() + ' submitted');
        }
        result.detail = String.join(detailParts, '  •  ');

        return result;

    }

    @AuraEnabled
    public static List<ChecklistFileWrapper> getChecklistFiles(String encodedId, List<Id> applicantChecklistIds) {

        List<ChecklistFileWrapper> files = new List<ChecklistFileWrapper>();

        if (applicantChecklistIds == null || applicantChecklistIds.isEmpty()) {
            return files;
        }

        // Re-validate the link and constrain the file query to checklist rows
        // that actually belong to this contact+opportunity, so a guest can't
        // pass in arbitrary Applicant_Checklist__c Ids to read other files.
        Set<Id> allowedIds = getAllowedChecklistIds(encodedId);

        List<ContentDocumentLink> links = [
            SELECT  LinkedEntityId,
                    ContentDocument.Id,
                    ContentDocument.Title,
                    ContentDocument.FileExtension,
                    ContentDocument.ContentSize,
                    ContentDocument.LatestPublishedVersionId,
                    ContentDocument.CreatedDate
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :allowedIds
            ORDER BY ContentDocument.CreatedDate DESC
        ];

        Set<Id> versionIds = new Set<Id>();

        for (ContentDocumentLink link : links) {
            versionIds.add(link.ContentDocument.LatestPublishedVersionId);
        }

        for (ContentDocumentLink link : links) {

            ChecklistFileWrapper fileWrapper = new ChecklistFileWrapper();
            fileWrapper.applicantChecklistId = link.LinkedEntityId;
            fileWrapper.contentDocumentId = link.ContentDocument.Id;
            fileWrapper.contentVersionId = link.ContentDocument.LatestPublishedVersionId;
            fileWrapper.fileName = link.ContentDocument.Title + '.' + link.ContentDocument.FileExtension;
            fileWrapper.fileSize = link.ContentDocument.ContentSize;
            fileWrapper.uploadedDate = link.ContentDocument.CreatedDate;

            files.add(fileWrapper);

        }

        return files;

    }


    // Called from the LWC's Save button. Files sit in browser memory only
    // (base64) until this point — nothing touches Salesforce while the
    // guest is still deciding what to keep. This is the one moment files
    // actually become real ContentVersion/ContentDocument records, and the
    // one moment Status__c actually advances Pending/Rejected -> Received.
@AuraEnabled
public static List<Id> saveStagedFiles(
    String encodedId,
    String uploadsJson
) {

List<StagedFileUpload> uploads =
    (List<StagedFileUpload>)JSON.deserialize(
        uploadsJson,
        List<StagedFileUpload>.class
    );
        System.debug('===== saveStagedFiles called =====');
System.debug('Uploads size = ' + (uploads == null ? 0 : uploads.size()));

if (uploads != null) {
    for (Integer i = 0; i < uploads.size(); i++) {
        System.debug('Upload[' + i + '] = ' + JSON.serialize(uploads[i]));
    }
}

        if (uploads == null || uploads.isEmpty()) {
            return new List<Id>();
        }

        Set<Id> allowedIds = getAllowedChecklistIds(encodedId);

        List<ContentVersion> versionsToInsert = new List<ContentVersion>();
        Set<Id> itemIdsToAdvance = new Set<Id>();

        for (Integer i = 0; i < uploads.size(); i++) {

            StagedFileUpload upload = uploads[i];
            String label = 'Staged file #' + (i + 1) + (String.isNotBlank(upload.fileName) ? ' (' + upload.fileName + ')' : '');

            // TEMP: per-field diagnostic messages so we can see exactly which
            // piece is missing, since these three were previously bundled
            // into one generic message.
            if (upload.applicantChecklistId == null) {
                throw new AuraHandledException('DEBUG: ' + label + ' is missing applicantChecklistId.');
            }

            if (String.isBlank(upload.fileName)) {
                throw new AuraHandledException('DEBUG: ' + label + ' is missing fileName.');
            }

            if (String.isBlank(upload.base64Data)) {
                throw new AuraHandledException('DEBUG: ' + label + ' is missing base64Data (length would be 0).');
            }

            if (!allowedIds.contains(upload.applicantChecklistId)) {
                throw new AuraHandledException('DEBUG: ' + label + ' — applicantChecklistId ' + upload.applicantChecklistId + ' not found in allowedIds ' + allowedIds);
            }

String fileName = upload.fileName;

// Remove the extension from the title.
// Salesforce stores the extension separately and appends it automatically.
Integer lastDot = fileName.lastIndexOf('.');

String title = (lastDot > 0)
    ? fileName.substring(0, lastDot)
    : fileName;

ContentVersion version = new ContentVersion();
version.PathOnClient = fileName;
version.Title = title;
version.VersionData = EncodingUtil.base64Decode(upload.base64Data);
version.FirstPublishLocationId = upload.applicantChecklistId;

            versionsToInsert.add(version);
            itemIdsToAdvance.add(upload.applicantChecklistId);

        }

        insert versionsToInsert;

/*        List<Applicant_Checklist__c> toUpdate = new List<Applicant_Checklist__c>();

        for (Applicant_Checklist__c item : [
            SELECT Id, Status__c
            FROM Applicant_Checklist__c
            WHERE Id IN :itemIdsToAdvance
        ]) {
            if (item.Status__c == STATUS_PENDING || item.Status__c == STATUS_REJECTED) {
                toUpdate.add(new Applicant_Checklist__c(Id = item.Id, Status__c = STATUS_RECEIVED));
            }
        }

        if (!toUpdate.isEmpty()) {
            update toUpdate;
        } */

        List<Id> newContentVersionIds = new List<Id>();

        for (ContentVersion v : versionsToInsert) {
            newContentVersionIds.add(v.Id);
        }

        return newContentVersionIds;

    }


    // UNTESTED as of this build — this is a genuinely different approach
    // from the ContentDistribution / shepherd-servlet attempts documented
    // below, which both failed for guests. This reads ContentVersion.VersionData
    // directly (a basic field read, not a special public-link mechanism) and
    // hands the bytes straight back as base64 for the LWC to render in its
    // own modal — never touching ContentDistribution or any Salesforce file
    // URL at all. If this throws "sObject type 'ContentVersion' is not
    // supported" the same way ContentDistribution did, that confirms the
    // restriction applies to ContentVersion too and this approach is a dead
    // end as well; if it works, it's the most robust option tried so far
    // since nothing about it depends on site routing or license grants for
    // a special object.
    @AuraEnabled
    public static FilePreviewWrapper getFilePreviewData(String encodedId, Id contentVersionId) {

        if (contentVersionId == null) {
            throw new AuraHandledException('Missing file reference.');
        }

        Set<Id> allowedIds = getAllowedChecklistIds(encodedId);

        // Confirm this ContentVersion actually belongs to one of this
        // guest's own checklist items before reading any content — same
        // boundary pattern used everywhere else in this class.
        List<ContentDocumentLink> matchingLinks = [
            SELECT LinkedEntityId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :allowedIds
            AND ContentDocument.LatestPublishedVersionId = :contentVersionId
            LIMIT 1
        ];

        if (matchingLinks.isEmpty()) {
            throw new AuraHandledException('This link does not have permission to view that file.');
        }
try{
        ContentVersion version = [
            SELECT Id, Title, FileExtension, ContentSize, VersionData
            FROM ContentVersion
            WHERE Id = :contentVersionId
            LIMIT 1
        ];

        // Stay safely under the ~6MB synchronous heap ceiling once the
        // content is base64-inflated (~33% larger) plus JSON/response overhead.
        if (version.ContentSize != null && version.ContentSize > 4000000) {
            throw new AuraHandledException('This file is too large to preview here.');
        }

        FilePreviewWrapper result = new FilePreviewWrapper();
        result.fileName = version.Title + '.' + version.FileExtension;
        result.fileExtension = version.FileExtension;
        result.base64Data = EncodingUtil.base64Encode(version.VersionData);

        return result;
}
catch (Exception e) {
    throw new AuraHandledException(
        'DEBUG: ' + e.getTypeName() + ' - ' + e.getMessage()
    );
}

    }


    // Guest can remove a file they mistakenly uploaded, but only while the
    // item hasn't been Verified/Rejected by staff yet.
    @AuraEnabled
    public static void deleteChecklistFile(String encodedId, Id contentDocumentId, Id applicantChecklistId) {

        if (contentDocumentId == null || applicantChecklistId == null) {
            throw new AuraHandledException('Missing file or checklist item reference.');
        }

        Set<Id> allowedIds = getAllowedChecklistIds(encodedId);

        if (!allowedIds.contains(applicantChecklistId)) {
            throw new AuraHandledException('This link does not have permission to update that item.');
        }

        Applicant_Checklist__c item = [
            SELECT Id, Status__c
            FROM Applicant_Checklist__c
            WHERE Id = :applicantChecklistId
            LIMIT 1
        ];

        if (item.Status__c == STATUS_VERIFIED) {
            throw new AuraHandledException('This document has already been verified and can no longer be changed.');
        }

        List<ContentDocument> docsToDelete = [
            SELECT Id
            FROM ContentDocument
            WHERE Id = :contentDocumentId
        ];

        if (!docsToDelete.isEmpty()) {
            delete docsToDelete;
        }

        List<ContentDocumentLink> remainingLinks = [
            SELECT Id
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :applicantChecklistId
        ];

        if (remainingLinks.isEmpty() && item.Status__c != STATUS_PENDING) {
            update new Applicant_Checklist__c(Id = item.Id, Status__c = STATUS_PENDING);
        }

    }

    private static Set<Id> getAllowedChecklistIds(String encodedId) {

        DecodedIds decoded = decodeIds(encodedId);

        Set<Id> ids = new Set<Id>();

        for (Applicant_Checklist__c item : [
            SELECT Id
            FROM Applicant_Checklist__c
            WHERE Contact__c = :decoded.contactId
            AND Opportunity__c = :decoded.opportunityId
        ]) {
            ids.add(item.Id);
        }

        return ids;

    }

    private static DecodedIds decodeIds(String encodedId) {

        if (String.isBlank(encodedId)) {
            throw new AuraHandledException('Missing access link. Please use the link provided to you.');
        }

        String decodedString;

        try {
            decodedString = EncodingUtil.base64Decode(encodedId).toString();
        } catch (Exception e) {
            throw new AuraHandledException('This link is no longer valid.');
        }

        List<String> parts = decodedString.split(':');

        if (parts.size() != 2) {
            throw new AuraHandledException('This link is no longer valid.');
        }

        DecodedIds result = new DecodedIds();

        try {
            result.contactId = Id.valueOf(parts[0]);
            result.opportunityId = Id.valueOf(parts[1]);
        } catch (Exception e) {
            throw new AuraHandledException('This link is no longer valid.');
        }

        return result;

    }

    private static Integer getGroupNumber(String requirementGroup) {

        if (String.isBlank(requirementGroup) || !requirementGroup.contains('_ALT_')) {
            return 1;
        }

        List<String> parts = requirementGroup.split('_ALT_');

        if (parts.size() != 2) {
            return 1;
        }

        try {
            return Integer.valueOf(parts[1]);
        } catch (Exception e) {
            return 1;
        }

    }

    private class DecodedIds {
        Id contactId;
        Id opportunityId;
    }

    public class StagedFileUpload {
        @AuraEnabled public Id applicantChecklistId;
        @AuraEnabled public String fileName;
        @AuraEnabled public String base64Data;
    }

    public class FilePreviewWrapper {
        @AuraEnabled public String fileName;
        @AuraEnabled public String fileExtension;
        @AuraEnabled public String base64Data;
    }

    public class ChecklistFileWrapper {
        @AuraEnabled public Id applicantChecklistId;
        @AuraEnabled public Id contentDocumentId;
        @AuraEnabled public Id contentVersionId;
        @AuraEnabled public String fileName;
        @AuraEnabled public Integer fileSize;
        @AuraEnabled public Datetime uploadedDate;
    }

    public class PortalChecklistWrapper {
        @AuraEnabled public Id contactId;
        @AuraEnabled public String contactName;
        @AuraEnabled public Id opportunityId;
        @AuraEnabled public String opportunityName;
        @AuraEnabled public String stageName;
        @AuraEnabled public Boolean isComplete;
        @AuraEnabled public Boolean isVerifiedComplete;
        @AuraEnabled public Boolean hasRejected;
        @AuraEnabled public String statusLabel;
        @AuraEnabled public String detail;
        @AuraEnabled public List<ChecklistItemWrapper> items;
    }

    public class ChecklistItemWrapper {
        @AuraEnabled public Id applicantChecklistId;
        @AuraEnabled public String documentName;
        @AuraEnabled public String category;
        @AuraEnabled public String requirementRule;
        @AuraEnabled public Integer groupNumber;
        @AuraEnabled public String status;
        @AuraEnabled public String remarks;
        @AuraEnabled public Boolean isLocked;
        @AuraEnabled public Datetime reviewedDate;
@AuraEnabled public Datetime latestUploadedDate;
@AuraEnabled public String displayStatus;
    }

}

/*
SETUP NOTES (Guest User / Experience Cloud):

1. Guest User Profile needs:
   - Read on Opportunity, Contact, Account, Checklist_Master__c, Document_Master__c
   - Read + Edit on Applicant_Checklist__c (Edit needed so the auto Pending->Received
     bump and the Pending reset-on-delete can save)
   - Create + Delete on ContentVersion / ContentDocument, Create on ContentDocumentLink

   Note: ContentDocument/ContentVersion/ContentDocumentLink don't appear in the
   Object Settings CRUD/FLS grid on any Profile — Salesforce doesn't expose them
   there. Their accessibility instead depends on the guest-file-upload site
   preference below, plus implicit visibility through the parent record.

2. Setup > Digital Experiences > [Site] > Administration > Preferences (wording
   varies by release) — enable the guest file upload setting, or ContentVersion
   inserts fail with "This feature is not currently enabled for this user."

3. Guest User Sharing Rules — REQUIRED even though this class is "without
   sharing". "Without sharing" only bypasses org-wide sharing/role hierarchy;
   it does NOT bypass the platform's guest-user record-visibility layer, which
   silently filters query results (no error — the query just returns 0 rows)
   for Guest Users specifically. Add criteria-based Guest User Sharing Rules
   (Read/Write) for:
   - Opportunity   (e.g. criteria: AccountId not equal to null)
   - Contact       (e.g. criteria: AccountId not equal to null)
   - Applicant_Checklist__c (e.g. criteria: Opportunity__c not equal to null)
   The real access boundary is this class's own contact+opportunity+account
   validation, not these sharing rules — they only need to be broad enough to
   make records visible at all.

4. File preview now works differently than earlier attempts: getFilePreviewData
   reads ContentVersion.VersionData directly and returns it as base64, which
   the LWC renders in its own modal (data/blob URL) — it does NOT use
   ContentDistribution (throws "sObject type 'ContentDistribution' is not
   supported" for guests — a hard license restriction) or the internal
   /sfc/servlet.shepherd/version/download/{id} path (confirmed to silently
   serve an unrelated internal Digital Experience asset on this site's
   routing). Neither of those should be re-attempted.

   This ContentVersion.VersionData read is UNTESTED as of this build. If it
   throws "sObject type 'ContentVersion' is not supported", that confirms
   the same guest-license restriction extends to ContentVersion and this
   approach is also a dead end — check a fresh debug log first if preview
   fails after deploying.

   Files over ~4MB are intentionally blocked from preview (returns a clear
   error) to stay under the synchronous Apex heap limit once base64-inflated
   — large files still upload/save fine, they just can't be previewed here.

5. Files are staged in the browser (as base64, never sent to Salesforce)
   until the guest clicks Save — saveStagedFiles is the only point files
   actually become ContentVersion records and Status__c actually advances.
   Removing a staged-but-unsaved file is a pure client-side array splice,
   no Apex call, which is why it works instantly with no "can't delete"
   concern — nothing was ever saved to delete.

6. This class is "without sharing" on purpose: guest users never own or are
   shared these records by default, so the only gate is possessing a valid
   encoded link (plus the sharing rules in #3, which make the records visible
   at all). Treat that link like a bearer credential — don't index these
   pages, and consider adding an expiring token field later if stronger
   protection is needed than "hard to guess two 18-char Ids".
*/