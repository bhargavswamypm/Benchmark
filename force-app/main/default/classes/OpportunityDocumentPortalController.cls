/**
 * Author: Bhargav
 * Purpose: Controller class for managing applicant document portal operations.
 * Handles portal initialization, fetching applicant checklist documents, saving
 * document verification details, deleting uploaded files, and retrieving uploaded
 * document information for external portal users.
 */
public without sharing class OpportunityDocumentPortalController {

@AuraEnabled
public static void savePortalVerification(
    PortalSaveRequest request
){

    if(request == null){
        throw new AuraHandledException(
            'Invalid Request'
        );
    }

    /*
     * Delete Files
     */

    if(request.filesToDelete != null &&
       !request.filesToDelete.isEmpty()){

        delete [

            SELECT Id

            FROM ContentDocument

            WHERE Id IN :request.filesToDelete

        ];

    }

    /*
     * Update Remarks & Status
     */

    if(request.checklistItems != null &&
       !request.checklistItems.isEmpty()){

        List<Applicant_Checklist__c> updates =
            new List<Applicant_Checklist__c>();

        for(ChecklistUpdate item :
            request.checklistItems){

            Applicant_Checklist__c record =
                new Applicant_Checklist__c();

            record.Id =
                item.applicantChecklistId;

            record.Status__c =
                item.status;

            record.Remarks__c =
                item.remarks;

            updates.add(record);

        }

        update updates;

    }

}

@AuraEnabled(cacheable=true)
public static List<DocumentChecklistResponse> getChecklist(
    Id contactId,
    Id opportunityId
) {

    if(contactId == null){
        throw new AuraHandledException('Contact Id is required.');
    }

    if(opportunityId == null){
        throw new AuraHandledException('Opportunity Id is required.');
    }

    List<DocumentChecklistResponse> response =
        new List<DocumentChecklistResponse>();

    for(Applicant_Checklist__c checklist : [

        SELECT
            Id,
            Status__c,
            Remarks__c,
            Reviewed_Date__c,

            Document_Master__c,
            Document_Master__r.Name,
            Document_Master__r.Document_Category__c,

            Checklist_Master__r.Requirement_Rule__c,
            Checklist_Master__r.Requirement_Group__c

        FROM Applicant_Checklist__c

        WHERE Contact__c = :contactId
        AND Opportunity__c = :opportunityId

        ORDER BY
            Document_Master__r.Document_Category__c,
            Document_Master__r.Name

    ]){

        DocumentChecklistResponse item =
            new DocumentChecklistResponse();

        item.applicantChecklistId = checklist.Id;

        item.documentName =
            checklist.Document_Master__r.Name;

        item.category =
            checklist.Document_Master__r.Document_Category__c;

        item.requirementRule =
            checklist.Checklist_Master__r.Requirement_Rule__c;

        item.groupNumber =
            getGroupNumber(
                checklist.Checklist_Master__r.Requirement_Group__c
            );

        item.status = checklist.Status__c;

        item.remarks = checklist.Remarks__c;

        item.reviewedDate =
            checklist.Reviewed_Date__c;

        response.add(item);

    }

    return response;

}

    @AuraEnabled(cacheable=true)
    public static PortalInitializationResponse initializePortal(
String token
    ) {

        Portal_Access__c portal = [

    SELECT
        Id,
        Contact__c,
        Opportunity__c,
        Status__c,
        Expiry_Date__c

    FROM Portal_Access__c

    WHERE Access_Token__c = :token

    LIMIT 1

];
        if(portal.Status__c != 'Active'){
    throw new AuraHandledException(
        'This link is no longer active.'
    );
}

if(portal.Expiry_Date__c != null &&
   portal.Expiry_Date__c < System.now()){

    throw new AuraHandledException(
        'This link has expired.'
    );
}
        
        Id contactId = portal.Contact__c;

Id opportunityId = portal.Opportunity__c;
        
        // Validate Input
        if(contactId == null){
            throw new AuraHandledException('Contact Id is required.');
        }

        if(opportunityId == null){
            throw new AuraHandledException('Opportunity Id is required.');
        }

        // Fetch Opportunity
        Opportunity opp = [
            SELECT Id,
                   Name,
                   StageName,
                   AccountId
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];

        // Fetch Contact
        Contact con = [
            SELECT Id,
                   Name,
                   Email,
                   AccountId
            FROM Contact
            WHERE Id = :contactId
            LIMIT 1
        ];

        // Security Validation
        if(opp.AccountId != con.AccountId){
            throw new AuraHandledException(
                'This applicant is not associated with this opportunity.'
            );
        }

        /*
         * Optional Business Validation
         * Uncomment if customers should upload documents
         * only when Opportunity reaches this stage.
         */

        /*
        if(opp.StageName != 'Documents Requested'){
            throw new AuraHandledException(
                'Document upload is not available for this opportunity.'
            );
        }
        */

        PortalInitializationResponse response =
            new PortalInitializationResponse();

        response.contactId = con.Id;
        response.contactName = con.Name;
        response.contactEmail = con.Email;

        response.opportunityId = opp.Id;
        response.opportunityName = opp.Name;
        response.opportunityStage = opp.StageName;

        response.success = true;

        return response;
    }

    /*
     * Response Wrapper
     */

	public class DocumentFileResponse{

    @AuraEnabled
    public Id applicantChecklistId;

    @AuraEnabled
    public Id contentDocumentId;

    @AuraEnabled
    public Id contentVersionId;

    @AuraEnabled
    public String fileName;

    @AuraEnabled
    public Integer fileSize;

    @AuraEnabled
    public Datetime uploadedDate;

}

    public class PortalInitializationResponse{

        @AuraEnabled
        public Boolean success;

        @AuraEnabled
        public Id contactId;

        @AuraEnabled
        public String contactName;

        @AuraEnabled
        public String contactEmail;

        @AuraEnabled
        public Id opportunityId;

        @AuraEnabled
        public String opportunityName;

        @AuraEnabled
        public String opportunityStage;

    }

	public class DocumentChecklistResponse{

    @AuraEnabled
    public Id applicantChecklistId;

    @AuraEnabled
    public String documentName;

    @AuraEnabled
    public String category;

    @AuraEnabled
    public String requirementRule;

    @AuraEnabled
    public Integer groupNumber;

    @AuraEnabled
    public String status;

    @AuraEnabled
    public String remarks;

    @AuraEnabled
    public Datetime reviewedDate;

}

private static Integer getGroupNumber(String requirementGroup){

    if(String.isBlank(requirementGroup)){
        return 1;
    }

    if(!requirementGroup.contains('_ALT_')){
        return 1;
    }

    List<String> parts =
        requirementGroup.split('_ALT_');

    if(parts.size() != 2){
        return 1;
    }

    try{
        return Integer.valueOf(parts[1]);
    }
    catch(Exception ex){
        return 1;
    }

}

@AuraEnabled(cacheable=true)
public static List<DocumentFileResponse> getChecklistFiles(
    List<Id> applicantChecklistIds
) {

    List<DocumentFileResponse> response =
        new List<DocumentFileResponse>();

    if(applicantChecklistIds == null ||
       applicantChecklistIds.isEmpty()){
        return response;
    }

    for(ContentDocumentLink link : [

        SELECT
            LinkedEntityId,
            ContentDocument.Id,
            ContentDocument.Title,
            ContentDocument.FileExtension,
            ContentDocument.ContentSize,
            ContentDocument.CreatedDate,
            ContentDocument.LatestPublishedVersionId

        FROM ContentDocumentLink

        WHERE LinkedEntityId IN :applicantChecklistIds

        ORDER BY ContentDocument.CreatedDate DESC

    ]){

        DocumentFileResponse file =
            new DocumentFileResponse();

        file.applicantChecklistId = link.LinkedEntityId;

        file.contentDocumentId =
            link.ContentDocument.Id;

        file.contentVersionId =
            link.ContentDocument.LatestPublishedVersionId;

        file.fileName =
            link.ContentDocument.Title +
            '.' +
            link.ContentDocument.FileExtension;

        file.fileSize =
            link.ContentDocument.ContentSize;

        file.uploadedDate =
            link.ContentDocument.CreatedDate;

        response.add(file);

    }

    return response;

}

	

}