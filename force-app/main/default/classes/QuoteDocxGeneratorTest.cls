@IsTest
private class QuoteDocxGeneratorTest {

    private class SuccessMock implements HttpCalloutMock {

        public HttpResponse respond(HttpRequest req) {

            HttpResponse res = new HttpResponse();

            String pdfBase64 =
                EncodingUtil.base64Encode(
                    Blob.valueOf('Dummy PDF')
                );

            res.setStatusCode(200);

            res.setBody(
                '{"pdf":"' + pdfBase64 + '"}'
            );

            return res;
        }
    }

    private class ErrorMock implements HttpCalloutMock {

        public HttpResponse respond(HttpRequest req) {

            HttpResponse res = new HttpResponse();

            res.setStatusCode(500);
            res.setBody('Server Error');

            return res;
        }
    }

    @TestSetup
    static void setupData() {

        Account acc = new Account(
            Name = 'Test Account'
        );
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = acc.Id
        );
        insert opp;

        Id pbId = Test.getStandardPricebookId();

        Product2 prod = new Product2(
            Name = 'Europe Package',
            IsActive = true
        );
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = pbId,
            Product2Id = prod.Id,
            UnitPrice = 1000,
            IsActive = true
        );
        insert pbe;

        Quote q = new Quote(
            Name = 'Test Quote',
            OpportunityId = opp.Id,
            Pricebook2Id = pbId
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
    static void testGenerateQuotePdfSuccess() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        Test.setMock(
            HttpCalloutMock.class,
            new SuccessMock()
        );

        Test.startTest();

        Blob result =
            QuoteDocxGenerator.generateQuotePdf(
                q.Id
            );

        Test.stopTest();

        System.assertNotEquals(
            null,
            result
        );

        System.assert(
            result.size() > 0
        );
    }

    @IsTest
    static void testGenerateQuotePdfCalloutFailure() {

        Quote q = [
            SELECT Id
            FROM Quote
            LIMIT 1
        ];

        Test.setMock(
            HttpCalloutMock.class,
            new ErrorMock()
        );

        Boolean exceptionThrown = false;

        Test.startTest();

        try {

            QuoteDocxGenerator.generateQuotePdf(
                q.Id
            );

        } catch (Exception e) {

            exceptionThrown = true;
        }

        Test.stopTest();

        System.assert(
            exceptionThrown
        );
    }

    @IsTest
    static void testGenerateQuotePdfInvalidQuote() {

        Boolean exceptionThrown = false;

        Test.setMock(
            HttpCalloutMock.class,
            new SuccessMock()
        );

        Test.startTest();

        try {

            QuoteDocxGenerator.generateQuotePdf(
                '0Q0XXXXXXXXXXXX'
            );

        } catch (Exception e) {

            exceptionThrown = true;
        }

        Test.stopTest();

        System.assert(
            exceptionThrown
        );
    }
}