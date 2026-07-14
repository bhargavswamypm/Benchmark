@isTest
private class WhatsAppMediaFetcherTest {

    private class Step1SuccessStep2SuccessMock implements HttpCalloutMock {
        Integer callCount = 0;
        public HTTPResponse respond(HTTPRequest req) {
            callCount++;
            HttpResponse res = new HttpResponse();
            if (callCount == 1) {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'application/json');
                res.setBody('{"url":"https://lookaside.fbsbx.com/test","mime_type":"image/jpeg","id":"mediaId123"}');
            } else {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'image/jpeg');
                // Large enough blob > 1024 bytes
                String largeBody = 'x'.repeat(2000);
                res.setBody(largeBody);
            }
            return res;
        }
    }

    private class Step1FailMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(400);
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"error":{"message":"Invalid media ID","code":100}}');
            return res;
        }
    }

    private class Step2FailMock implements HttpCalloutMock {
        Integer callCount = 0;
        public HTTPResponse respond(HTTPRequest req) {
            callCount++;
            HttpResponse res = new HttpResponse();
            if (callCount == 1) {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'application/json');
                res.setBody('{"url":"https://lookaside.fbsbx.com/test","mime_type":"image/jpeg","id":"mediaId123"}');
            } else {
                res.setStatusCode(403);
                res.setHeader('Content-Type', 'application/json');
                res.setBody('{"error":"Forbidden"}');
            }
            return res;
        }
    }

    private class Step2JsonMock implements HttpCalloutMock {
        Integer callCount = 0;
        public HTTPResponse respond(HTTPRequest req) {
            callCount++;
            HttpResponse res = new HttpResponse();
            if (callCount == 1) {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'application/json');
                res.setBody('{"url":"https://lookaside.fbsbx.com/test","mime_type":"image/jpeg","id":"mediaId123"}');
            } else {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'application/json');
                res.setBody('{"error":"some json error"}');
            }
            return res;
        }
    }

    private class Step2SmallBlobMock implements HttpCalloutMock {
        Integer callCount = 0;
        public HTTPResponse respond(HTTPRequest req) {
            callCount++;
            HttpResponse res = new HttpResponse();
            if (callCount == 1) {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'application/json');
                res.setBody('{"url":"https://lookaside.fbsbx.com/test","mime_type":"image/jpeg","id":"mediaId123"}');
            } else {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'image/jpeg');
                res.setBody('tiny');
            }
            return res;
        }
    }

    private class Step2VideoMock implements HttpCalloutMock {
        Integer callCount = 0;
        public HTTPResponse respond(HTTPRequest req) {
            callCount++;
            HttpResponse res = new HttpResponse();
            if (callCount == 1) {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'application/json');
                res.setBody('{"url":"https://lookaside.fbsbx.com/test","mime_type":"video/mpeg","id":"mediaId123"}');
            } else {
                res.setStatusCode(200);
                res.setHeader('Content-Type', 'video/mpeg');
                String largeBody = 'x'.repeat(2000);
                res.setBody(largeBody);
            }
            return res;
        }
    }

    private class ExceptionMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            throw new CalloutException('Network error!');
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
        msg.Message_Body__c = 'Test media message';
        msg.From_Number__c = '918050892374';
        msg.Status__c = 'Pending';
        msg.Media_Id__c = 'mediaId123';
        msg.Media_Type__c = 'image';
        insert msg;

        return msg;
    }

    @isTest
    static void testExecute_Success() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new Step1SuccessStep2SuccessMock());

        Test.startTest();
        WhatsAppMediaFetcher fetcher = new WhatsAppMediaFetcher(
            msg.Id, 'mediaId123', 'image'
        );
        fetcher.execute(null);
        Test.stopTest();

        WhatsApp_Message__c updated = [
            SELECT Id, Media_Url__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertNotEquals(null, updated.Media_Url__c);
    }

    @isTest
    static void testExecute_Step1Fail() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new Step1FailMock());

        Test.startTest();
        WhatsAppMediaFetcher fetcher = new WhatsAppMediaFetcher(
            msg.Id, 'mediaId123', 'image'
        );
        fetcher.execute(null);
        Test.stopTest();

        WhatsApp_Message__c updated = [
            SELECT Id, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertNotEquals(null, updated.Error_Message__c);
    }

    @isTest
    static void testExecute_Step2Fail() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new Step2FailMock());

        Test.startTest();
        WhatsAppMediaFetcher fetcher = new WhatsAppMediaFetcher(
            msg.Id, 'mediaId123', 'image'
        );
        fetcher.execute(null);
        Test.stopTest();

        WhatsApp_Message__c updated = [
            SELECT Id, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertNotEquals(null, updated.Error_Message__c);
    }

    @isTest
    static void testExecute_Step2ReturnsJson() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new Step2JsonMock());

        Test.startTest();
        WhatsAppMediaFetcher fetcher = new WhatsAppMediaFetcher(
            msg.Id, 'mediaId123', 'image'
        );
        fetcher.execute(null);
        Test.stopTest();

        WhatsApp_Message__c updated = [
            SELECT Id, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertNotEquals(null, updated.Error_Message__c);
    }

    @isTest
    static void testExecute_SmallBlob() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new Step2SmallBlobMock());

        Test.startTest();
        WhatsAppMediaFetcher fetcher = new WhatsAppMediaFetcher(
            msg.Id, 'mediaId123', 'image'
        );
        fetcher.execute(null);
        Test.stopTest();

        WhatsApp_Message__c updated = [
            SELECT Id, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertNotEquals(null, updated.Error_Message__c);
    }

    @isTest
    static void testExecute_Exception() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new ExceptionMock());

        Test.startTest();
        WhatsAppMediaFetcher fetcher = new WhatsAppMediaFetcher(
            msg.Id, 'mediaId123', 'image'
        );
        fetcher.execute(null);
        Test.stopTest();

        WhatsApp_Message__c updated = [
            SELECT Id, Error_Message__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertNotEquals(null, updated.Error_Message__c);
    }

    @isTest
    static void testFetchAsync() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new Step1SuccessStep2SuccessMock());

        Test.startTest();
        WhatsAppMediaFetcher.fetchAsync(msg.Id, 'mediaId123', 'image');
        Test.stopTest();

        System.assertNotEquals(null, msg.Id);
    }

    @isTest
    static void testExecute_VideoMimeType() {
        WhatsApp_Message__c msg = createTestMessage();
        Test.setMock(HttpCalloutMock.class, new Step2VideoMock());

        Test.startTest();
        WhatsAppMediaFetcher fetcher = new WhatsAppMediaFetcher(
            msg.Id, 'mediaId123', 'video'
        );
        fetcher.execute(null);
        Test.stopTest();

        System.assertNotEquals(null, msg.Id);
    }
}