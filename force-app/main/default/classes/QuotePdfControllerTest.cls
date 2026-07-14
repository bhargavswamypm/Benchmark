@IsTest
private class QuotePdfControllerTest {

    @TestSetup
    static void setupData() {

        Account acc = new Account(
            Name = 'Test Account'
        );
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = acc.Id
        );
        insert opp;

        Id standardPricebookId =
            Test.getStandardPricebookId();

        Product2 prod = new Product2(
            Name = 'Europe Package',
            IsActive = true
        );
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = standardPricebookId,
            Product2Id = prod.Id,
            UnitPrice = 1000,
            IsActive = true
        );
        insert pbe;

        Quote q = new Quote(
            Name = 'Test Quote',
            OpportunityId = opp.Id,
            Pricebook2Id = standardPricebookId,
            Tax = 100
        );
        insert q;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId = q.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 2,
            UnitPrice = 1000
        );
        insert qli;
    }

    @IsTest
    static void testConstructorWithoutQuoteId() {

        Test.startTest();

        PageReference pageRef =
            new PageReference('/apex/TestPage');

        Test.setCurrentPage(pageRef);

        QuotePdfController controller =
            new QuotePdfController();

        Test.stopTest();

        System.assertEquals(
            null,
            controller.quote
        );
    }

    @IsTest
    static void testConstructorWithQuoteId() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        PageReference pageRef =
            new PageReference('/apex/TestPage');

        pageRef.getParameters().put(
            'id',
            q.Id
        );

        Test.setCurrentPage(pageRef);

        Test.startTest();

        QuotePdfController controller =
            new QuotePdfController();

        Test.stopTest();

        System.assertNotEquals(
            null,
            controller.quote
        );

        System.assertEquals(
            q.Id,
            controller.quote.Id
        );

        System.assert(
            controller.lineItems.size() > 0
        );

        System.assertNotEquals(
            null,
            controller.subtotal
        );

        System.assertNotEquals(
            null,
            controller.tax
        );

        System.assertEquals(
            controller.subtotal +
            controller.tax,
            controller.grandTotal
        );
    }
}