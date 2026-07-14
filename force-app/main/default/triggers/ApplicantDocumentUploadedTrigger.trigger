trigger ApplicantDocumentUploadedTrigger
on ApplicantDocumentUploaded__e (after insert) {

    System.debug('==============================');
    System.debug('PLATFORM EVENT RECEIVED');
    System.debug('==============================');

    for (ApplicantDocumentUploaded__e evt : Trigger.New) {
        System.debug(evt.ApplicantChecklistId__c);
        System.debug(evt.ContentDocumentId__c);
    }
}