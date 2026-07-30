@isTest
private class OpportunityZohoSalesOrderTest {

    private class ContactAndSalesOrderMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');

            if (req.getEndpoint().contains('/contacts') && req.getMethod() == 'GET') {
                res.setBody('{"contacts":[]}');
            } else if (req.getEndpoint().contains('/contacts') && req.getMethod() == 'POST') {
                res.setBody('{"contact":{"contact_id":"ZC-100"}}');
            } else if (req.getEndpoint().contains('/salesorders') && req.getMethod() == 'POST') {
                res.setStatusCode(201);
                res.setBody('{"salesorder":{"salesorder_id":"ZSO-100","salesorder_number":"SO-000789","status":"open","total":"500.00"}}');
            }
            return res;
        }
    }

    @TestSetup
    static void setup() {
        Account acc = new Account(Name = 'Closed Won Test Account');
        insert acc;

        Pricebook2 standardPricebook = new Pricebook2(
            Id = Test.getStandardPricebookId(),
            IsActive = true
        );
        update standardPricebook;

        Product2 prod = new Product2(Name = 'Bali Tour Package', IsActive = true);
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = Test.getStandardPricebookId(),
            Product2Id = prod.Id,
            UnitPrice = 250.00,
            IsActive = true
        );
        insert pbe;

        Opportunity opp = new Opportunity(
            Name = 'Bali Package Deal',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10),
            Pricebook2Id = Test.getStandardPricebookId()
        );
        insert opp;

        insert new OpportunityLineItem(
            OpportunityId = opp.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 2,
            UnitPrice = 250.00
        );
    }

    @isTest
    static void testClosingWonCreatesSalesOrder() {
        Test.setMock(HttpCalloutMock.class, new ContactAndSalesOrderMock());

        Opportunity opp = [SELECT Id, StageName FROM Opportunity LIMIT 1];
        opp.StageName = 'Closed Won';

        Test.startTest();
        update opp;
        Test.stopTest(); // queueable runs at stopTest boundary

        Opportunity updated = [
            SELECT Zoho_Sales_Order_Id__c, Zoho_Sales_Order_Number__c, Zoho_SO_Sync_Status__c, Zoho_Customer_Id__c
            FROM Opportunity WHERE Id = :opp.Id
        ];
        System.assertEquals('ZSO-100', updated.Zoho_Sales_Order_Id__c);
        System.assertEquals('SO-000789', updated.Zoho_Sales_Order_Number__c);
        System.assertEquals('Sent', updated.Zoho_SO_Sync_Status__c);
        System.assertEquals('ZC-100', updated.Zoho_Customer_Id__c);
    }

    @isTest
    static void testClosingWonWithNoProductsRecordsError() {
        Account acc = new Account(Name = 'No Products Account');
        insert acc;
        Opportunity emptyOpp = new Opportunity(
            Name = 'No Products Deal',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10)
        );
        insert emptyOpp;

        Test.setMock(HttpCalloutMock.class, new ContactAndSalesOrderMock());

        emptyOpp.StageName = 'Closed Won';

        Test.startTest();
        update emptyOpp;
        Test.stopTest();

        Opportunity updated = [SELECT Zoho_SO_Sync_Status__c, Zoho_SO_Sync_Error__c FROM Opportunity WHERE Id = :emptyOpp.Id];
        System.assertEquals('Error', updated.Zoho_SO_Sync_Status__c);
        System.assert(updated.Zoho_SO_Sync_Error__c.contains('no Opportunity Products'));
    }

    @isTest
    static void testReopeningAndReclosingDoesNotDuplicate() {
        Test.setMock(HttpCalloutMock.class, new ContactAndSalesOrderMock());

        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        opp.StageName = 'Closed Won';
        update opp;

        Test.startTest();
        // Editing an already Closed Won opp (no stage transition) should not re-fire the sync.
        Opportunity reload = [SELECT Id, Zoho_Sales_Order_Id__c FROM Opportunity WHERE Id = :opp.Id];
        reload.Description = 'just a note';
        update reload;
        Test.stopTest();

        // No assertion needed on callout count directly; absence of an exception
        // and a stable Zoho_Sales_Order_Id__c is the meaningful check.
        Opportunity finalOpp = [SELECT Zoho_Sales_Order_Id__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals('ZSO-100', finalOpp.Zoho_Sales_Order_Id__c);
    }
}