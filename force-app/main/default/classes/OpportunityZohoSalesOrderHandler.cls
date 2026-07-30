/**
 * Detects Opportunities that just transitioned into Closed Won and don't
 * already have a Zoho Sales Order, and hands them off to the async
 * Queueable (triggers can't make callouts synchronously).
 */
public with sharing class OpportunityZohoSalesOrderHandler {

    private static final String CLOSED_WON_STAGE = 'Closed Won';

    public static void handleAfterUpdate(List<Opportunity> newRecords, Map<Id, Opportunity> oldMap) {
        List<Id> toSync = new List<Id>();

        for (Opportunity opp : newRecords) {
            Opportunity oldOpp = oldMap.get(opp.Id);
            Boolean justClosedWon = opp.StageName == CLOSED_WON_STAGE && oldOpp.StageName != CLOSED_WON_STAGE;
            Boolean alreadySynced = String.isNotBlank(opp.Zoho_Sales_Order_Id__c);

            if (justClosedWon && !alreadySynced) {
                toSync.add(opp.Id);
            }
        }

        if (!toSync.isEmpty()) {
            System.enqueueJob(new ZohoBooksSalesOrderSyncQueueable(toSync));
        }
    }
}