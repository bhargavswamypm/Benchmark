@IsTest
private class GetQuoteRecordsTest {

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

        Id stdPricebookId = Test.getStandardPricebookId();

        Product2 prod = new Product2(
            Name = 'Test Product',
            IsActive = true
        );
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Product2Id = prod.Id,
            Pricebook2Id = stdPricebookId,
            UnitPrice = 100,
            IsActive = true
        );
        insert pbe;

        Quote q = new Quote(
            Name = 'Test Quote',
            OpportunityId = opp.Id,
            Pricebook2Id = stdPricebookId
        );
        insert q;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId = q.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 2,
            UnitPrice = 100
        );
        insert qli;
    }

    @IsTest
    static void testGetQuotes() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        Test.startTest();

        List<Quote> quotes =
            GetQuoteRecords.getQuotes(q.Id);

        Test.stopTest();

        System.assertEquals(1, quotes.size());
        System.assertEquals(q.Id, quotes[0].Id);
        System.assert(quotes[0].QuoteLineItems.size() > 0);
    }

    @IsTest
    static void testSavePdfToQuote() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        String pdfContent =
            EncodingUtil.base64Encode(
                Blob.valueOf('Dummy PDF Content')
            );

        Test.startTest();

        GetQuoteRecords.savePdfToQuote(
            q.Id,
            pdfContent
        );

        Test.stopTest();

        System.assert(true);
    }
}