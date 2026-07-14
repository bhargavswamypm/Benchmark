/**
 * Author: Bhargav
 * Purpose: Wrapper class used to capture uploaded file details from the portal.
 * Stores the related Applicant Checklist record, file name, and Base64 encoded
 * file data received from the portal upload component.
 */
public class FileUploadRequest{

    @AuraEnabled
    public Id applicantChecklistId;

    @AuraEnabled
    public String fileName;

    @AuraEnabled
    public String base64Data;

}