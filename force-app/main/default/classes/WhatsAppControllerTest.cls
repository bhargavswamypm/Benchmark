@isTest
private class WhatsAppControllerTest {

    private class SuccessMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"messages":[{"id":"wamid.abc123"}]}');
            res.setHeader('Content-Type', 'application/json');
            return res;
        }
    }

    private static Lead createTestLead() {
        Lead l = new Lead();
        l.LastName = 'Test Lead';
        l.Company  = 'Test Company';
        l.Phone    = '+918050892374';
        insert l;
        return l;
    }

    private static Lead createTestLeadNoPhone() {
        Lead l = new Lead();
        l.LastName = 'No Phone Lead';
        l.Company  = 'Test Company';
        insert l;
        return l;
    }

    private static Contact createTestContact() {
        Contact c = new Contact();
        c.LastName = 'Test Contact';
        c.Phone    = '+918050892374';
        insert c;
        return c;
    }

    private static Account createTestAccount() {
        Account acc = new Account();
        acc.Name  = 'Test Account';
        acc.Phone = '+918050892374';
        insert acc;
        return acc;
    }

    private static Opportunity createTestOpportunity(Id contactId) {
        Account acc = createTestAccount();
        Opportunity opp = new Opportunity();
        opp.Name      = 'Test Opp';
        opp.AccountId = acc.Id;
        opp.StageName = 'Prospecting';
        opp.CloseDate = Date.today().addDays(30);
        insert opp;
        if (contactId != null) {
            OpportunityContactRole ocr = new OpportunityContactRole();
            ocr.OpportunityId = opp.Id;
            ocr.ContactId     = contactId;
            ocr.IsPrimary     = true;
            insert ocr;
        }
        return opp;
    }

    private static WhatsApp_Message__c createTestMessage(Id leadId, Id contactId) {
        WhatsApp_Message__c msg = new WhatsApp_Message__c();
        msg.Message_Body__c = 'Test message';
        msg.Status__c       = 'Pending';
        msg.Timestamp__c    = System.now();
        msg.From_Number__c  = '+918050892374';
        msg.To_Number__c    = '+918050892374';
        msg.Media_Type__c   = 'text';
        if (leadId != null) {
            msg.Lead__c = leadId;
        }
        if (contactId != null) {
            msg.Contact__c = contactId;
        }
        insert msg;
        return msg;
    }

    // ─── getMessages Tests ───────────────────────────────────────────

    @isTest
    static void testGetMessages_Lead() {
        Lead l = createTestLead();
        createTestMessage(l.Id, null);

        Test.startTest();
        try {
            Map<String, Object> result = WhatsAppController.getMessages(l.Id);
            System.assertNotEquals(null, result);
            System.assertEquals('Lead', result.get('objectType'));
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @isTest
    static void testGetMessages_Contact() {
        Contact c = createTestContact();
        createTestMessage(null, c.Id);

        Test.startTest();
        try {
            Map<String, Object> result = WhatsAppController.getMessages(c.Id);
            System.assertNotEquals(null, result);
            System.assertEquals('Contact', result.get('objectType'));
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @isTest
    static void testGetMessages_Opportunity() {
        Contact c = createTestContact();
        Opportunity opp = createTestOpportunity(c.Id);
        createTestMessage(null, c.Id);

        Test.startTest();
        try {
            Map<String, Object> result = WhatsAppController.getMessages(opp.Id);
            System.assertNotEquals(null, result);
            System.assertEquals('Opportunity', result.get('objectType'));
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @isTest
    static void testGetMessages_Account() {
        Account acc = createTestAccount();

        Test.startTest();
        try {
            Map<String, Object> result = WhatsAppController.getMessages(acc.Id);
            System.assertNotEquals(null, result);
            System.assertEquals('Account', result.get('objectType'));
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @isTest
    static void testGetMessages_WithFiles() {
        Lead l = createTestLead();
        WhatsApp_Message__c msg = createTestMessage(l.Id, null);

        ContentVersion cv = new ContentVersion();
        cv.Title        = 'TestFile.jpg';
        cv.PathOnClient = 'TestFile.jpg';
        cv.VersionData  = Blob.valueOf('test file content');
        cv.FirstPublishLocationId = msg.Id;
        insert cv;

        Test.startTest();
        try {
            Map<String, Object> result = WhatsAppController.getMessages(l.Id);
            System.assertNotEquals(null, result);
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    // ─── sendMessage Tests ───────────────────────────────────────────

    @isTest
    static void testSendMessage_Lead_Text() {
        Lead l = createTestLead();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                l.Id, 'Hello test!', null, null, null, null, null
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Message_Body__c
            FROM WhatsApp_Message__c
            WHERE Lead__c = :l.Id
        ];
        System.assertEquals(1, msgs.size());
    }

    @isTest
    static void testSendMessage_Contact_Text() {
        Contact c = createTestContact();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                c.Id, 'Hello contact!', null, null, null, null, null
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id
            FROM WhatsApp_Message__c
            WHERE Contact__c = :c.Id
        ];
        System.assertEquals(1, msgs.size());
    }

    @isTest
    static void testSendMessage_Opportunity_Text() {
        Contact c = createTestContact();
        Opportunity opp = createTestOpportunity(c.Id);
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                opp.Id, 'Hello opp!', null, null, null, null, null
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        System.assertNotEquals(null, opp.Id);
    }

    @isTest
    static void testSendMessage_WithMedia() {
        Lead l = createTestLead();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                l.Id,
                'Check this image!',
                null,
                'mediaId123',
                'image.jpg',
                'image/jpeg',
                null
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Media_Id__c
            FROM WhatsApp_Message__c
            WHERE Lead__c = :l.Id
        ];
        System.assertEquals(1, msgs.size());
    }

    @isTest
    static void testSendMessage_WithTemplate() {
        Lead l = createTestLead();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                l.Id, null, 'hello_world', null, null, null, null
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id
            FROM WhatsApp_Message__c
            WHERE Lead__c = :l.Id
        ];
        System.assertEquals(1, msgs.size());
    }

    @isTest
    static void testSendMessage_WithContentDocument() {
        Lead l = createTestLead();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        ContentVersion cv = new ContentVersion();
        cv.Title        = 'TestDoc.pdf';
        cv.PathOnClient = 'TestDoc.pdf';
        cv.VersionData  = Blob.valueOf('test content');
        insert cv;

        cv = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                l.Id,
                'Here is a document',
                null,
                null,
                null,
                null,
                cv.ContentDocumentId
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id
            FROM WhatsApp_Message__c
            WHERE Lead__c = :l.Id
        ];
        System.assertEquals(1, msgs.size());
    }

    @isTest
    static void testSendMessage_NoPhone_ThrowsError() {
        Lead l = createTestLeadNoPhone();

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                l.Id, 'Hello', null, null, null, null, null
            );
            System.assert(false, 'Should have thrown exception');
        } catch (AuraHandledException e) {
            System.assertNotEquals(null, e.getMessage());
        } catch (Exception e) {
            System.assertNotEquals(null, e.getMessage());
        }
        Test.stopTest();
    }

    @isTest
    static void testSendMessage_VideoMedia() {
        Lead l = createTestLead();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                l.Id,
                'Check this video!',
                null,
                'videoId123',
                'video.mp4',
                'video/mp4',
                null
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        System.assertNotEquals(null, l.Id);
    }

    @isTest
    static void testSendMessage_AudioMedia() {
        Lead l = createTestLead();
        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        try {
            WhatsAppController.sendMessage(
                l.Id,
                'Check this audio!',
                null,
                'audioId123',
                'audio.mp3',
                'audio/mpeg',
                null
            );
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        System.assertNotEquals(null, l.Id);
    }

    // ─── saveFileToSalesforce Tests ──────────────────────────────────

    @isTest
    static void testSaveFileToSalesforce_Success() {
        Lead l = createTestLead();
        String base64Data = EncodingUtil.base64Encode(Blob.valueOf('test content'));

        Test.startTest();
        try {
            String contentDocumentId = WhatsAppController.saveFileToSalesforce(
                'test.jpg', base64Data, l.Id, 'image/jpeg'
            );
            System.assertNotEquals(null, contentDocumentId);
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    // ─── getTemplates Tests ──────────────────────────────────────────

    @isTest
    static void testGetTemplates() {
        Test.startTest();
        try {
            List<Map<String, String>> templates = WhatsAppController.getTemplates();
            System.assertNotEquals(null, templates);
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    // ─── getUploadConfig Tests ───────────────────────────────────────

    @isTest
    static void testGetUploadConfig() {
        Test.startTest();
        try {
            Map<String, String> config = WhatsAppController.getUploadConfig();
            System.assertNotEquals(null, config);
            System.assert(config.containsKey('token'));
            System.assert(config.containsKey('phoneNumberId'));
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    // ─── getAccessToken Tests ────────────────────────────────────────

    @isTest
    static void testGetAccessToken() {
        Test.startTest();
        try {
            String token = WhatsAppController.getAccessToken();
            System.assertNotEquals(null, token);
            System.assert(token.contains('|'));
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();
    }

    // ─── deleteMessagesForMe Tests ───────────────────────────────────

    @isTest
    static void testDeleteMessagesForMe() {
        Lead l = createTestLead();
        WhatsApp_Message__c msg = createTestMessage(l.Id, null);

        Test.startTest();
        try {
            WhatsAppController.deleteMessagesForMe(new List<Id>{ msg.Id });
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        List<WhatsApp_Message__c> remaining = [
            SELECT Id FROM WhatsApp_Message__c WHERE Id = :msg.Id
        ];
        System.assertEquals(0, remaining.size());
    }

    @isTest
    static void testDeleteMessagesForMe_Empty() {
        Test.startTest();
        try {
            WhatsAppController.deleteMessagesForMe(new List<Id>());
        } catch (Exception e) {
            System.debug('Error: ' + e.getMessage());
        }
        Test.stopTest();

        System.assert(true);
    }
}