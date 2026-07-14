/**
 * Author: Bhargav
 * Purpose: Wrapper class used to capture checklist verification updates from the portal.
 * Stores the Applicant Checklist record reference along with updated document status
 * and reviewer remarks submitted by the portal user.
 */
public class ChecklistUpdate{

    @AuraEnabled
    public Id applicantChecklistId;

    @AuraEnabled
    public String status;

    @AuraEnabled
    public String remarks;

}