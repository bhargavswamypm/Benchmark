/**
 * Creates a Zoho Books Sales Order for each Opportunity Id passed in, using
 * the Opportunity's line items as the sales order's line items.
 *
 * Runs as a Queueable (not inline in the trigger) because Apex triggers
 * cannot make synchronous callouts. Processes records in chunks of
 * CHUNK_SIZE and re-enqueues itself for any remainder, so a bulk update of
 * many Opportunities to Closed Won at once doesn't blow the
 * 100-callouts-per-transaction limit.
 */
public with sharing class ZohoBooksSalesOrderSyncQueueable implements Queueable, Database.AllowsCallouts {

    @TestVisible
    private static final Integer CHUNK_SIZE = 25;

    private List<Id> opportunityIds;

    public ZohoBooksSalesOrderSyncQueueable(List<Id> opportunityIds) {
        this.opportunityIds = opportunityIds;
    }

    public void execute(QueueableContext context) {
        List<Id> currentChunk = new List<Id>();
        List<Id> remainder = new List<Id>();

        for (Integer i = 0; i < opportunityIds.size(); i++) {
            if (i < CHUNK_SIZE) {
                currentChunk.add(opportunityIds[i]);
            } else {
                remainder.add(opportunityIds[i]);
            }
        }

        processChunk(currentChunk);

        if (!remainder.isEmpty() && Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new ZohoBooksSalesOrderSyncQueueable(remainder));
        }
    }

    private void processChunk(List<Id> ids) {
Map<Id, Opportunity> opps = new Map<Id, Opportunity>([
    SELECT Id,
           Name,
           AccountId,
           Account.Name,
           Account.Zoho_Customer_Id__c,
           CloseDate
    FROM Opportunity
    WHERE Id IN :ids
]);
        
        Map<Id, String> accountEmailMap = new Map<Id, String>();

Set<Id> accountIds = new Set<Id>();

for (Opportunity opp : opps.values()) {
    if (opp.AccountId != null) {
        accountIds.add(opp.AccountId);
    }
}

for (Contact c : [
    SELECT AccountId, Email
    FROM Contact
    WHERE AccountId IN :accountIds
          AND Email != NULL
    ORDER BY CreatedDate ASC 
]) {
    if (!accountEmailMap.containsKey(c.AccountId)) {
        accountEmailMap.put(c.AccountId, c.Email);
    }
}

        Map<Id, List<OpportunityLineItem>> lineItemsByOppId = new Map<Id, List<OpportunityLineItem>>();
        for (OpportunityLineItem oli : [
            SELECT OpportunityId, Quantity, UnitPrice, PricebookEntry.Product2.Name
            FROM OpportunityLineItem
            WHERE OpportunityId IN :ids
        ]) {
            if (!lineItemsByOppId.containsKey(oli.OpportunityId)) {
                lineItemsByOppId.put(oli.OpportunityId, new List<OpportunityLineItem>());
            }
            lineItemsByOppId.get(oli.OpportunityId).add(oli);
        }

        List<Opportunity> toUpdate = new List<Opportunity>();

        for (Opportunity opp : opps.values()) {
            try {
                List<OpportunityLineItem> products = lineItemsByOppId.get(opp.Id);
                if (products == null || products.isEmpty()) {
                    throw new ZohoBooksSalesOrderCreateService.ZohoSalesOrderException(
                        'Opportunity has no Opportunity Products — nothing to send to Zoho Books.'
                    );
                }

String customerId = opp.Account.Zoho_Customer_Id__c;

if (String.isBlank(customerId)) {

    String email = accountEmailMap.get(opp.AccountId);

    customerId = ZohoBooksContactService.findOrCreateContactId(
        opp.Account.Name,
        email
    );

    if (opp.AccountId != null) {
        update new Account(
            Id = opp.AccountId,
            Zoho_Customer_Id__c = customerId
        );
    }
}
                List<ZohoBooksSalesOrderCreateService.LineItemInput> lineItems = new List<ZohoBooksSalesOrderCreateService.LineItemInput>();
                for (OpportunityLineItem oli : products) {
                    ZohoBooksSalesOrderCreateService.LineItemInput input = new ZohoBooksSalesOrderCreateService.LineItemInput();
                    input.name = oli.PricebookEntry.Product2.Name;
                    input.rate = oli.UnitPrice == null ? 0 : oli.UnitPrice;
                    input.quantity = oli.Quantity == null ? 1 : oli.Quantity;
                    lineItems.add(input);
                }

                ZohoInvoiceWrapper created = ZohoBooksSalesOrderCreateService.createSalesOrder(customerId, opp.CloseDate,opp.Name, lineItems);

                opp.Zoho_Customer_Id__c = customerId;
                opp.Zoho_Sales_Order_Id__c = created.invoiceId;
                opp.Zoho_Sales_Order_Number__c = created.invoiceNumber;
                opp.Zoho_SO_Sync_Status__c = 'Sent';
                opp.Zoho_SO_Sync_Error__c = null;
                opp.Zoho_SO_Last_Synced__c = System.now();

            } catch (Exception ex) {
                opp.Zoho_SO_Sync_Status__c = 'Error';
                opp.Zoho_SO_Sync_Error__c = ex.getMessage().left(255);
                opp.Zoho_SO_Last_Synced__c = System.now();
            }
            toUpdate.add(opp);
        }

        if (!toUpdate.isEmpty()) {
            Database.update(toUpdate, false);
        }
    }
}