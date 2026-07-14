/**
 * Author: Bhargav
 * Purpose: Wrapper class used to hold document portal save request data.
 * Contains uploaded files, files marked for deletion, and checklist status updates
 * submitted from the portal for processing by the controller.
 */
public class PortalSaveRequest{

    @AuraEnabled
    public List<FileUploadRequest> filesToUpload;

    @AuraEnabled
    public List<Id> filesToDelete;

    @AuraEnabled
    public List<ChecklistUpdate> checklistItems;

}