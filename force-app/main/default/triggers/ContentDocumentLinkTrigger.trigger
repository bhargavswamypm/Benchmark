trigger ContentDocumentLinkTrigger on ContentDocumentLink (after insert) {

    List<ApplicantDocumentUploaded__e> events = new List<ApplicantDocumentUploaded__e>();

    for (ContentDocumentLink cdl : Trigger.new) {

        if (cdl.LinkedEntityId.getSObjectType() == Applicant_Checklist__c.SObjectType) {

            events.add(
                new ApplicantDocumentUploaded__e(
                    ApplicantChecklistId__c = String.valueOf(cdl.LinkedEntityId),
                    ContentDocumentId__c = String.valueOf(cdl.ContentDocumentId)
                )
            );
        }
    }

    if (!events.isEmpty()) {
        Database.SaveResult[] results = EventBus.publish(events);

        for (Database.SaveResult sr : results) {
            if (!sr.isSuccess()) {
                System.debug('Event publish failed : ' + sr.getErrors());
            }
        }
    }
}