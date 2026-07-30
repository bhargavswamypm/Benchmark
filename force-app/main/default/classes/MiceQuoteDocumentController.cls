public with sharing class MiceQuoteDocumentController {

    private static final String TAG_QUOTE = 'Quote PDF';
    private static final String STATUS_NOT_SUBMITTED = 'Not Submitted';
    private static final String STATUS_PENDING = 'Pending Approval';
    private static final String STATUS_APPROVED = 'Approved';
    private static final String STATUS_REJECTED = 'Rejected';

    public class QuoteDocumentWrapper {
        @AuraEnabled public Id documentId;
        @AuraEnabled public Id versionId;
        @AuraEnabled public String title;
        @AuraEnabled public String createdDate;
        @AuraEnabled public String fileType;
        @AuraEnabled public String email;
        @AuraEnabled public String approvalStatus;
        @AuraEnabled public String rejectionReason;
        @AuraEnabled public Boolean emailSent;
    }

    public class PendingApprovalWrapper {
        @AuraEnabled public Id workItemId;
        @AuraEnabled public Id fileDocumentId;
        @AuraEnabled public String fileTitle;
    }

    private static Set<Id> getLinkedContentDocumentIds(Id opportunityId) {
        Set<Id> docIds = new Set<Id>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :opportunityId
        ]) {
            docIds.add(link.ContentDocumentId);
        }
        return docIds;
    }

    private static String getPrimaryContactEmail(Id opportunityId) {
        List<OpportunityContactRole> roles = [
            SELECT Contact.Email
            FROM OpportunityContactRole
            WHERE OpportunityId = :opportunityId AND IsPrimary = true
            LIMIT 1
        ];
        return roles.isEmpty() ? null : roles[0].Contact.Email;
    }

    @AuraEnabled(cacheable=false)
    public static QuoteDocumentWrapper getQuoteDocument(Id opportunityId) {
        Set<Id> docIds = getLinkedContentDocumentIds(opportunityId);
        if (docIds.isEmpty()) {
            return null;
        }

        List<ContentVersion> versions = [
            SELECT Id, ContentDocumentId, Title, CreatedDate, FileType
            FROM ContentVersion
            WHERE Document_Tag__c = :TAG_QUOTE
              AND ContentDocumentId IN :docIds
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        if (versions.isEmpty()) {
            return null;
        }

        ContentVersion latest = versions[0];

        Opportunity opp = [
            SELECT Approval_Status__c, Rejection_Reason__c, Email_Sent__c
            FROM Opportunity
            WHERE Id = :opportunityId
        ];

        QuoteDocumentWrapper wrapper = new QuoteDocumentWrapper();
        wrapper.documentId = latest.ContentDocumentId;
        wrapper.versionId = latest.Id;
        wrapper.title = latest.Title;
        wrapper.createdDate = latest.CreatedDate.format();
        wrapper.fileType = latest.FileType;
        wrapper.email = getPrimaryContactEmail(opportunityId);
        wrapper.approvalStatus = String.isBlank(opp.Approval_Status__c) ? STATUS_NOT_SUBMITTED : opp.Approval_Status__c;
        wrapper.rejectionReason = opp.Rejection_Reason__c;
        wrapper.emailSent = opp.Email_Sent__c;
        return wrapper;
    }

    @AuraEnabled(cacheable=false)
    public static void tagQuoteDocument(Id contentDocumentId) {
        try {
            ContentVersion cv = [
                SELECT Id
                FROM ContentVersion
                WHERE ContentDocumentId = :contentDocumentId
                AND IsLatest = true
                LIMIT 1
            ];
            cv.Document_Tag__c = TAG_QUOTE;
            update cv;

            Id opportunityId = getOpportunityIdFromLink(contentDocumentId);
            if (opportunityId != null) {
                Opportunity opp = new Opportunity(
                    Id = opportunityId,
                    Approval_Status__c = STATUS_NOT_SUBMITTED,
                    Rejection_Reason__c = null,
                    Email_Sent__c = false,
                    Quote_Document_Id__c = contentDocumentId
                );
                update opp;
            }
        } catch (Exception e) {
            throw new AuraHandledException('Error tagging document: ' + e.getMessage());
        }
    }

    private static Id getOpportunityIdFromLink(Id contentDocumentId) {
        for (ContentDocumentLink link : [
            SELECT LinkedEntityId
            FROM ContentDocumentLink
            WHERE ContentDocumentId = :contentDocumentId
            LIMIT 5
        ]) {
            if (String.valueOf(link.LinkedEntityId).startsWith('006')) {
                return link.LinkedEntityId;
            }
        }
        return null;
    }

    @AuraEnabled(cacheable=false)
    public static void replaceQuoteDocument(Id opportunityId, Id contentDocumentId, String fileName, String fileBase64) {
        try {
            insert new ContentVersion(
                ContentDocumentId = contentDocumentId,
                Title = fileName,
                PathOnClient = fileName,
                VersionData = EncodingUtil.base64Decode(fileBase64),
                Document_Tag__c = TAG_QUOTE
            );
            update new Opportunity(
                Id = opportunityId,
                Approval_Status__c = STATUS_NOT_SUBMITTED,
                Rejection_Reason__c = null,
                Email_Sent__c = false,
                Quote_Document_Id__c = contentDocumentId
            );
        } catch (Exception e) {
            throw new AuraHandledException('Error replacing document: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static void submitForApproval(Id opportunityId) {
        try {
            update new Opportunity(
                Id = opportunityId,
                Approval_Status__c = STATUS_PENDING,
                StageName = 'Internal Approval',
                Rejection_Reason__c = null
            );

            Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
            req.setObjectId(opportunityId);
            req.setSubmitterId(UserInfo.getUserId());
            req.setComments('Proposal submitted for internal approval review.');

            Approval.ProcessResult result = Approval.process(req);

            if (!result.isSuccess()) {
                throw new AuraHandledException('Approval submission did not succeed. Check the entry criteria on the MICE Approval process.');
            }
        } catch (Exception e) {
            throw new AuraHandledException('Error submitting for approval: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static PendingApprovalWrapper getPendingApprovalForCurrentUser(Id opportunityId) {
        List<ProcessInstanceWorkitem> items = [
            SELECT Id
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :opportunityId
              AND ActorId = :UserInfo.getUserId()
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (items.isEmpty()) {
            return null;
        }

        Set<Id> docIds = getLinkedContentDocumentIds(opportunityId);
        List<ContentVersion> versions = [
            SELECT ContentDocumentId, Title
            FROM ContentVersion
            WHERE Document_Tag__c = :TAG_QUOTE
              AND ContentDocumentId IN :docIds
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (versions.isEmpty()) {
            return null;
        }

        PendingApprovalWrapper wrapper = new PendingApprovalWrapper();
        wrapper.workItemId = items[0].Id;
        wrapper.fileDocumentId = versions[0].ContentDocumentId;
        wrapper.fileTitle = versions[0].Title;
        return wrapper;
    }

    @AuraEnabled
    public static void approveQuoteRequest(Id workItemId) {
        try {
            Approval.ProcessWorkitemRequest req = new Approval.ProcessWorkitemRequest();
            req.setWorkitemId(workItemId);
            req.setAction('Approve');
            req.setComments('Approved.');
            Approval.process(req);
        } catch (Exception e) {
            throw new AuraHandledException('Error approving: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static void rejectQuoteRequest(Id workItemId, Id opportunityId, String comments) {
        try {
            Approval.ProcessWorkitemRequest req = new Approval.ProcessWorkitemRequest();
            req.setWorkitemId(workItemId);
            req.setAction('Reject');
            req.setComments(comments);
            Approval.process(req);

            update new Opportunity(
                Id = opportunityId,
                Rejection_Reason__c = comments,
                StageName = 'Proposal Development'
            );
        } catch (Exception e) {
            throw new AuraHandledException('Error rejecting: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static void sendQuoteEmail(Id opportunityId, Id contentDocumentId) {
        List<OpportunityContactRole> roles = [
            SELECT ContactId
            FROM OpportunityContactRole
            WHERE OpportunityId = :opportunityId AND IsPrimary = true
            LIMIT 1
        ];

        if (roles.isEmpty() || roles[0].ContactId == null) {
            throw new AuraHandledException('No Primary Contact found on this Opportunity.');
        }

        Id contactId = roles[0].ContactId;

        EmailTemplate template = [
            SELECT Id
            FROM EmailTemplate
            WHERE Name = 'Quote Email Template'
            LIMIT 1
        ];

        ContentVersion latest = [
            SELECT Title, PathOnClient, VersionData
            FROM ContentVersion
            WHERE ContentDocumentId = :contentDocumentId
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        Messaging.EmailFileAttachment attachment = new Messaging.EmailFileAttachment();
        attachment.setFileName(latest.PathOnClient);
        attachment.setBody(latest.VersionData);

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setTemplateId(template.Id);
        email.setTargetObjectId(contactId);
        email.setWhatId(opportunityId);
        email.setFileAttachments(new List<Messaging.EmailFileAttachment>{ attachment });
        email.setSaveAsActivity(true);

        Messaging.SendEmailResult[] results = Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
        if (!results[0].isSuccess()) {
            throw new AuraHandledException('Failed to send email: ' + results[0].getErrors()[0].getMessage());
        }

        update new Opportunity(
            Id = opportunityId,
            StageName = 'Proposal Shared',
            Email_Sent__c = true
        );
    }
}