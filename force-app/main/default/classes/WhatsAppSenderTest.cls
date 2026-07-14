@isTest
private class WhatsAppSenderTest {
    
    private class SuccessMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"messages":[{"id":"wamid.abc123xyz"}],"contacts":[{"wa_id":"918050892374"}]}');
            return res;
        }
    }
    
    private class FailMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(400);
            res.setBody('{"error":{"message":"Invalid phone number","code":100}}');
            return res;
        }
    }
    
    private class ExceptionMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            throw new CalloutException('Connection timeout!');
        }
    }
    
    private static WhatsApp_Message__c createTestMessage() {
        Lead testLead = new Lead();
        testLead.LastName = 'Test Lead';
        testLead.Company = 'Test Company';
        testLead.Phone = '918050892374';
        insert testLead;
        
        WhatsApp_Message__c msg = new WhatsApp_Message__c();
        msg.Lead__c = testLead.Id;
        msg.Message_Body__c = 'Hello test message!';
        //msg.Direction__c = 'Outgoing';
        msg.From_Number__c = '918050892374';
        msg.Status__c = 'Pending';
        insert msg;
        
        return msg;
    }
    
    @isTest
    static void testExecute_Success() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());
        
        Test.startTest();
        WhatsAppSender sender = new WhatsAppSender(
            msg.Id,
            '918050892374',
            'Hello test message!',
            '1151286028065426'
        );
        sender.execute(null);
        Test.stopTest();
        
        WhatsApp_Message__c updated = [
            SELECT Id, Status__c, WhatsApp_Message_Id__c, WhatsApp_Response__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertEquals('Sent', updated.Status__c);
        System.assertEquals('wamid.abc123xyz', updated.WhatsApp_Message_Id__c);
    }
    
    @isTest
    static void testExecute_Failed() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new FailMock());
        
        Test.startTest();
        WhatsAppSender sender = new WhatsAppSender(
            msg.Id,
            '918050892374',
            'Hello test message!',
            '1151286028065426'
        );
        sender.execute(null);
        Test.stopTest();
        
        WhatsApp_Message__c updated = [
            SELECT Id, Status__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertEquals('Failed', updated.Status__c);
    }
    
    @isTest
    static void testExecute_Exception() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new ExceptionMock());
        
        Test.startTest();
        WhatsAppSender sender = new WhatsAppSender(
            msg.Id,
            '918050892374',
            'Hello test message!',
            '1151286028065426'
        );
        sender.execute(null);
        Test.stopTest();
        
        WhatsApp_Message__c updated = [
            SELECT Id, Status__c, WhatsApp_Response__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertEquals('Failed', updated.Status__c);
        System.assertNotEquals(null, updated.WhatsApp_Response__c);
    }
    
    @isTest
    static void testSendAsync() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());
        
        Test.startTest();
        WhatsAppSender.sendAsync(
            msg.Id,
            '918050892374',
            'Hello test message!',
            '1151286028065426'
        );
        Test.stopTest();
        
        WhatsApp_Message__c updated = [
            SELECT Id, Status__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertEquals('Sent', updated.Status__c);
    }
}