trigger RejectionReason on Opportunity (after update) {
    OpportunityQuoteDocumentController.backfillRejectionReasons(Trigger.newMap, Trigger.oldMap);
}