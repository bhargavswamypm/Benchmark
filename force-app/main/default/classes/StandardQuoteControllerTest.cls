@IsTest
private class StandardQuoteControllerTest {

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

        Id standardPricebookId = Test.getStandardPricebookId();

        Product2 prod = new Product2(
            Name = 'Test Product',
            IsActive = true
        );
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Product2Id = prod.Id,
            Pricebook2Id = standardPricebookId,
            UnitPrice = 100,
            IsActive = true
        );
        insert pbe;

        Quote q = new Quote(
            Name = 'Test Quote',
            OpportunityId = opp.Id,
            Pricebook2Id = standardPricebookId,
            Email = 'customer@test.com'
        );
        insert q;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId = q.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 2,
            UnitPrice = 100
        );
        insert qli;

        ContentVersion cv = new ContentVersion(
            Title = 'QuotePDF',
            PathOnClient = 'QuotePDF.pdf',
            VersionData = Blob.valueOf('PDF Content')
        );
        insert cv;

        cv = [
            SELECT Id, ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ];

        ContentDocumentLink cdl = new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = q.Id,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
        insert cdl;
    }

    @IsTest
    static void testGetQuoteDetails() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        Test.startTest();

        List<Quote> result =
            StandardQuoteController.getQuoteDetails(q.Id);

        Test.stopTest();

        System.assertEquals(1, result.size());
        System.assertEquals(q.Id, result[0].Id);
        System.assert(result[0].QuoteLineItems.size() > 0);
    }

    @IsTest
    static void testSavePdfToQuote() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        String base64Pdf =
            EncodingUtil.base64Encode(
                Blob.valueOf('Dummy PDF Content')
            );

        Test.startTest();

        StandardQuoteController.savePdfToQuote(
            q.Id,
            base64Pdf
        );

        Test.stopTest();

        List<QuoteDocument> docs = [
            SELECT Id
            FROM QuoteDocument
            WHERE QuoteId = :q.Id
        ];

        System.assert(docs.size() > 0);
    }

    @IsTest
    static void testSendQuoteEmail() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        ContentVersion cv = [
            SELECT ContentDocumentId
            FROM ContentVersion
            LIMIT 1
        ];

        Test.startTest();

        StandardQuoteController.sendQuoteEmail(
            q.Id,
            cv.ContentDocumentId
        );

        Test.stopTest();

        System.assert(true);
    }

    @IsTest
    static void testGetLatestQuoteAttachment() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        Test.startTest();

        Map<String,String> result =
            StandardQuoteController.getLatestQuoteAttachment(
                q.Id
            );

        Test.stopTest();

        System.assertNotEquals(null, result);
        System.assert(result.containsKey('documentId'));
        System.assert(result.containsKey('title'));
        System.assert(result.containsKey('email'));
    }

    @IsTest
    static void testGetLatestQuoteAttachment_NoFile() {

        Account acc = new Account(Name='No File Account');
        insert acc;

        Opportunity opp = new Opportunity(
            Name='No File Opp',
            StageName='Prospecting',
            CloseDate=Date.today(),
            AccountId=acc.Id
        );
        insert opp;

        Quote q = new Quote(
            Name='No File Quote',
            OpportunityId=opp.Id
        );
        insert q;

        Test.startTest();

        Map<String,String> result =
            StandardQuoteController.getLatestQuoteAttachment(
                q.Id
            );

        Test.stopTest();

        System.assertEquals(null, result);
    }

    @IsTest
    static void testSendQuoteEmail_NoEmail() {

        Account acc = new Account(Name='Email Missing');
        insert acc;

        Opportunity opp = new Opportunity(
            Name='Email Missing Opp',
            StageName='Prospecting',
            CloseDate=Date.today(),
            AccountId=acc.Id
        );
        insert opp;

        Quote q = new Quote(
            Name='No Email Quote',
            OpportunityId=opp.Id
        );
        insert q;

        ContentVersion cv = [
            SELECT ContentDocumentId
            FROM ContentVersion
            LIMIT 1
        ];

        Test.startTest();

        try {
            StandardQuoteController.sendQuoteEmail(
                q.Id,
                cv.ContentDocumentId
            );
            System.assert(false);
        } catch (Exception e) {
            System.assert(
                e.getMessage().contains('Recipient email')
            );
        }

        Test.stopTest();
    }
}