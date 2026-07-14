@isTest
private class WhatsAppTemplateSenderTest {

    // ─────────────────────────────────────────────────────────────────────────
    // HTTP MOCKS
    // ─────────────────────────────────────────────────────────────────────────

    private class SuccessMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"messages":[{"id":"wamid.ABC123XYZ"}]}');
            return res;
        }
    }

    private class FailMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(400);
            res.setBody('{"error":{"message":"Bad Request","code":400}}');
            return res;
        }
    }

    private class EmptyMessagesMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"messages":[]}');
            return res;
        }
    }

    private class NoMessageKeyMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"status":"ok"}');
            return res;
        }
    }

    private class ExceptionMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            throw new CalloutException('Connection timed out');
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // HELPERS
    // ─────────────────────────────────────────────────────────────────────────

    private static WhatsApp_Message__c createMessage() {
        WhatsApp_Message__c msg = new WhatsApp_Message__c(
            Status__c = 'Pending'
        );
        insert msg;
        return msg;
    }

    private static Lead createLead() {
        Lead l = new Lead(
            FirstName = 'John',
            LastName  = 'Doe',
            Company   = 'Test Co',
            Phone     = '9999999999',
            Email     = 'john' + DateTime.now().getTime() + '@test.com',
            Status    = 'Open - Not Contacted'
        );
        insert l;
        return l;
    }

    private static Contact createContact() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        Contact c = new Contact(
            FirstName = 'Jane',
            LastName  = 'Smith',
            AccountId = acc.Id,
            Phone     = '8888888888'
        );
        insert c;
        return c;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 1 — Success with Lead + variable substitution
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testSuccess_LeadWithVariable() {
        WhatsApp_Message__c msg = createMessage();
        Lead l = createLead();

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543210', 'hello_world',
            'en_US', '1234567890', true, l.Id
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c, WhatsApp_Message_Id__c, WhatsApp_Response__c
             FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Sent', result.Status__c,
            'Status should be Sent.');
        System.assertEquals('wamid.ABC123XYZ', result.WhatsApp_Message_Id__c,
            'WAMID should be extracted from response.');
        System.assert(result.WhatsApp_Response__c.contains('wamid'),
            'Response body should be stored.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 2 — Success with Contact + variable substitution
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testSuccess_ContactWithVariable() {
        WhatsApp_Message__c msg = createMessage();
        Contact c = createContact();

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543211', 'hello_world',
            'en_US', '1234567890', true, c.Id
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c, WhatsApp_Message_Id__c
             FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Sent', result.Status__c,
            'Status should be Sent for Contact.');
        System.assertEquals('wamid.ABC123XYZ', result.WhatsApp_Message_Id__c,
            'WAMID should match mock.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 3 — Success with no variable (variableExists = false)
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testSuccess_NoVariable() {
        WhatsApp_Message__c msg = createMessage();

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543212', 'hello_world',
            'en_US', '1234567890', false, null
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Sent', result.Status__c,
            'Status should be Sent without variable.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 4 — variableExists true but recipientId null
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testSuccess_VariableTrue_NullRecipient() {
        WhatsApp_Message__c msg = createMessage();

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543213', 'hello_world',
            'en_US', '1234567890', true, null
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Sent', result.Status__c,
            'Should send successfully when recipientId is null.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 5 — Failed: non-200 HTTP response
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testFailed_Non200Response() {
        WhatsApp_Message__c msg = createMessage();

        Test.setMock(HttpCalloutMock.class, new FailMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543214', 'hello_world',
            'en_US', '1234567890', false, null
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c, WhatsApp_Response__c
             FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Failed', result.Status__c,
            'Status should be Failed for non-200.');
        System.assert(result.WhatsApp_Response__c.contains('Bad Request'),
            'Error body should be stored.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 6 — Failed: callout throws exception
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testFailed_CalloutException() {
        WhatsApp_Message__c msg = createMessage();

        Test.setMock(HttpCalloutMock.class, new ExceptionMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543215', 'hello_world',
            'en_US', '1234567890', false, null
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c, WhatsApp_Response__c
             FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Failed', result.Status__c,
            'Status should be Failed on exception.');
        System.assert(result.WhatsApp_Response__c.contains('Connection timed out'),
            'Exception message should be stored.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 7 — Failed: empty messages array
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testFailed_EmptyMessagesArray() {
        WhatsApp_Message__c msg = createMessage();

        Test.setMock(HttpCalloutMock.class, new EmptyMessagesMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543216', 'hello_world',
            'en_US', '1234567890', false, null
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Failed', result.Status__c,
            'Status should be Failed when messages array is empty.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 8 — Failed: no messages key in response
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testFailed_NoMessagesKey() {
        WhatsApp_Message__c msg = createMessage();

        Test.setMock(HttpCalloutMock.class, new NoMessageKeyMock());

        Test.startTest();
        WhatsAppTemplateSender.sendAsync(
            msg.Id, '919876543217', 'hello_world',
            'en_US', '1234567890', false, null
        );
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Failed', result.Status__c,
            'Status should be Failed when messages key missing.');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 9 — Direct constructor path
    // ─────────────────────────────────────────────────────────────────────────
    @isTest
    static void testDirectConstructor() {
        WhatsApp_Message__c msg = createMessage();
        Lead l = createLead();

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        WhatsAppTemplateSender sender = new WhatsAppTemplateSender(
            msg.Id, '919876543218', 'hello_world',
            'en_US', '1234567890', true, l.Id
        );
        System.enqueueJob(sender);
        Test.stopTest();

        WhatsApp_Message__c result =
            [SELECT Status__c, WhatsApp_Message_Id__c
             FROM WhatsApp_Message__c WHERE Id = :msg.Id];

        System.assertEquals('Sent', result.Status__c,
            'Direct constructor should result in Sent.');
        System.assertEquals('wamid.ABC123XYZ', result.WhatsApp_Message_Id__c,
            'WAMID should be set via direct constructor path.');
    }
}