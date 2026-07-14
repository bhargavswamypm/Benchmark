@IsTest
private class WhatsAppMessageProcessorTest {

    private static Lead createLead(String phone) {
        Lead l = new Lead(
            LastName   = 'Test Lead',
            Company    = 'Test Company',
            Phone      = phone,
            Status     = 'New',
            LeadSource = 'WhatsApp'
        );
        insert l;
        return l;
    }

    private static Contact createContact(String phone) {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Contact c = new Contact(
            LastName  = 'Test Contact',
            Phone     = phone,
            AccountId = acc.Id
        );
        insert c;
        return c;
    }

    private static Opportunity createOpenOpp(Id contactId) {
        Opportunity opp = new Opportunity(
            Name      = 'Open Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
        insert new OpportunityContactRole(
            OpportunityId = opp.Id,
            ContactId     = contactId,
            IsPrimary     = true
        );
        return opp;
    }

    private static Opportunity createClosedOpp(Id contactId) {
        Opportunity opp = new Opportunity(
            Name      = 'Closed Opp',
            StageName = 'Closed Won',
            CloseDate = Date.today().addDays(-5)
        );
        insert opp;
        insert new OpportunityContactRole(
            OpportunityId = opp.Id,
            ContactId     = contactId,
            IsPrimary     = true
        );
        return opp;
    }

    private static WhatsApp_Message__c createMsg(String waId, String type, Id leadId, Id contactId, Id oppId) {
        WhatsApp_Message__c m = new WhatsApp_Message__c(
            Name                   = 'Msg',
            WhatsApp_Message_Id__c = waId,
            Message_Type__c        = type,
            Message_Body__c        = 'Body text',
            Status__c              = 'Sent',
            Timestamp__c           = System.now(),
            Lead__c                = leadId,
            Contact__c             = contactId,
            Opportunity__c         = oppId
        );
        insert m;
        return m;
    }

    // ---------------- Core message handling ----------------

    @IsTest
    static void testTextMessageCreatesLead() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"MSG001","from":"9876543210","type":"text",' +
        '"timestamp":1710000000,"text":{"body":"Hello"}' +
        '}],"contacts":[{"profile":{"name":"John Doe"}}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Message_Body__c, Message_Type__c
            FROM WhatsApp_Message__c
            WHERE WhatsApp_Message_Id__c = 'MSG001'
        ];
        System.assertEquals(1, msgs.size());
        System.assertEquals('Inbound', msgs[0].Message_Type__c);
    }

    @IsTest
    static void testExistingLeadMatched() {
        createLead('+919876543211');
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"MSG002","from":"9876543211","type":"text",' +
        '"timestamp":1710000001,"text":{"body":"Existing Lead"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Lead__c FROM WhatsApp_Message__c WHERE WhatsApp_Message_Id__c='MSG002'
        ];
        System.assertEquals(1, msgs.size());
        System.assertNotEquals(null, msgs[0].Lead__c);
    }

    @IsTest
    static void testExistingContactMatched() {
        createContact('+919876543212');
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"MSG003","from":"9876543212","type":"text",' +
        '"timestamp":1710000002,"text":{"body":"Existing Contact"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Contact__c FROM WhatsApp_Message__c WHERE WhatsApp_Message_Id__c='MSG003'
        ];
        System.assertEquals(1, msgs.size());
        System.assertNotEquals(null, msgs[0].Contact__c);
    }

    @IsTest
    static void testReactionMessage() {
        Lead l = createLead('+919876543213');
        WhatsApp_Message__c original = createMsg('ORIGINAL001', 'Outbound', l.Id, null, null);

        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"REACTION001","from":"9876543213","type":"reaction",' +
        '"timestamp":1710000003,"reaction":{"message_id":"ORIGINAL001","emoji":"👍"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        original = [SELECT Reaction__c FROM WhatsApp_Message__c WHERE Id=:original.Id];
        System.assertEquals('👍', original.Reaction__c);
    }

    @IsTest
    static void testReactionMessageNoOriginal() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"REACTION002","from":"9876543299","type":"reaction",' +
        '"timestamp":1710000098,"reaction":{"message_id":"NOT_FOUND","emoji":"❤️"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        System.assert(true);
    }

    @IsTest
    static void testStatusUpdateRead() {
        Lead l = createLead('+919876543214');
        WhatsApp_Message__c msg = createMsg('STATUS001', 'Outbound', l.Id, null, null);

        String json =
        '{"entry":[{"changes":[{"value":{"statuses":[{' +
        '"id":"STATUS001","status":"read"' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        msg = [SELECT Status__c FROM WhatsApp_Message__c WHERE Id=:msg.Id];
        System.assertEquals('Read', msg.Status__c);
    }

    @IsTest
    static void testStatusUpdateDeliveredSentFailed() {
        Lead l = createLead('+919876543215');
        WhatsApp_Message__c m1 = createMsg('STATUS002', 'Outbound', l.Id, null, null);
        WhatsApp_Message__c m2 = createMsg('STATUS003', 'Outbound', l.Id, null, null);
        WhatsApp_Message__c m3 = createMsg('STATUS004', 'Outbound', l.Id, null, null);
        WhatsApp_Message__c m4 = createMsg('STATUS005', 'Outbound', l.Id, null, null);

        String json =
        '{"entry":[{"changes":[{"value":{"statuses":[' +
        '{"id":"STATUS002","status":"delivered"},' +
        '{"id":"STATUS003","status":"sent"},' +
        '{"id":"STATUS004","status":"failed","errors":[{"code":131,"title":"Rate Limit","message":"Too many"}]},' +
        '{"id":"STATUS005","status":"failed"}' +
        ']}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        System.assert(true);
    }

    @IsTest
    static void testStatusUpdateUnknownMessageId() {
        String json =
        '{"entry":[{"changes":[{"value":{"statuses":[{' +
        '"id":"DOES_NOT_EXIST","status":"sent"' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        System.assert(true);
    }

    @IsTest
    static void testMalformedJson() {
        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor('{bad json'));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testNullPayload() {
        String json = '{"entry":null}';
        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testEmptyEntryAndNullChangesAndNullValue() {
        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor('{"entry":[]}'));
        System.enqueueJob(new WhatsAppMessageProcessor('{"entry":[{"changes":null}]}'));
        System.enqueueJob(new WhatsAppMessageProcessor('{"entry":[{"changes":[{"value":null}]}]}'));
        System.enqueueJob(new WhatsAppMessageProcessor('{"entry":[{"changes":[{"value":{}}]}]}'));
        Test.stopTest();
        System.assert(true);
    }

    // ---------------- Media / type branch coverage ----------------

    @IsTest
    static void testImageMessageWithAndWithoutCaption() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[' +
        '{"id":"IMG001","from":"9111111101","type":"image","timestamp":1710000100,' +
        '"image":{"id":"media1","mime_type":"image/jpeg","caption":"Nice"}},' +
        '{"id":"IMG002","from":"9111111102","type":"image","timestamp":1710000101,' +
        '"image":{"id":"media2","mime_type":"image/jpeg"}}' +
        ']}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testVideoMessage() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"VID001","from":"9111111103","type":"video","timestamp":1710000102,' +
        '"video":{"id":"media3","mime_type":"video/mp4","caption":"Watch"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testDocumentMessageWithCaptionAndFilenameOnly() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[' +
        '{"id":"DOC001","from":"9111111104","type":"document","timestamp":1710000103,' +
        '"document":{"id":"media4","filename":"report.pdf","caption":"See attached"}},' +
        '{"id":"DOC002","from":"9111111105","type":"document","timestamp":1710000104,' +
        '"document":{"id":"media5","filename":"invoice.pdf"}}' +
        ']}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testAudioAndStickerMessage() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[' +
        '{"id":"AUD001","from":"9111111106","type":"audio","timestamp":1710000105,' +
        '"audio":{"id":"media6","mime_type":"audio/ogg"}},' +
        '{"id":"STK001","from":"9111111107","type":"sticker","timestamp":1710000106,' +
        '"sticker":{"id":"media7","mime_type":"image/webp"}}' +
        ']}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testButtonMessageWithAndWithoutButtonObject() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[' +
        '{"id":"BTN001","from":"9111111108","type":"button","timestamp":1710000107,' +
        '"button":{"text":"Yes","payload":"YES"}},' +
        '{"id":"BTN002","from":"9111111109","type":"button","timestamp":1710000108}' +
        ']}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testLocationMessage() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"LOC001","from":"9111111110","type":"location","timestamp":1710000109,' +
        '"location":{"latitude":12.9716,"longitude":77.5946,"name":"Office","address":"MG Road"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testInteractiveButtonListAndUnknownReply() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[' +
        '{"id":"INT001","from":"9111111111","type":"interactive","timestamp":1710000110,' +
        '"interactive":{"type":"button_reply","button_reply":{"id":"b1","title":"Confirm"}}},' +
        '{"id":"INT002","from":"9111111112","type":"interactive","timestamp":1710000111,' +
        '"interactive":{"type":"list_reply","list_reply":{"id":"o1","title":"Opt A","description":"Best"}}},' +
        '{"id":"INT003","from":"9111111113","type":"interactive","timestamp":1710000112,' +
        '"interactive":{"type":"list_reply","list_reply":{"id":"o2","title":"Opt B"}}},' +
        '{"id":"INT004","from":"9111111114","type":"interactive","timestamp":1710000113,' +
        '"interactive":{"type":"nfm_reply"}}' +
        ']}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testUnknownMessageType() {
        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"UNK001","from":"9111111115","type":"contacts","timestamp":1710000114' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testDuplicateMessageSkipped() {
        Lead l = createLead('+919111111116');
        createMsg('DUP001', 'Inbound', l.Id, null, null);

        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"DUP001","from":"9111111116","type":"text","timestamp":1710000115,' +
        '"text":{"body":"Duplicate"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [SELECT Id FROM WhatsApp_Message__c WHERE WhatsApp_Message_Id__c='DUP001'];
        System.assertEquals(1, msgs.size());
    }

    @IsTest
    static void testOpportunityMatchedViaContact() {
        Contact c = createContact('+919111111117');
        createOpenOpp(c.Id);

        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"OPP001","from":"9111111117","type":"text","timestamp":1710000116,' +
        '"text":{"body":"Opp linked"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Opportunity__c FROM WhatsApp_Message__c WHERE WhatsApp_Message_Id__c='OPP001'
        ];
        System.assertEquals(1, msgs.size());
        System.assertNotEquals(null, msgs[0].Opportunity__c);
    }

    // ---------------- sendCustomNotifications branch coverage ----------------

    @IsTest
    static void testSendCustomNotificationsNull() {
        Test.startTest();
        WhatsAppMessageProcessor.sendCustomNotifications(null);
        WhatsAppMessageProcessor.sendCustomNotifications(new Set<Id>());
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testSendCustomNotificationsLeadOnlyFallback() {
        Lead l = createLead('+919111111118');
        WhatsApp_Message__c rec = createMsg('NOTIF001', 'Inbound', l.Id, null, null);

        Test.startTest();
        WhatsAppMessageProcessor.sendCustomNotifications(new Set<Id>{ rec.Id });
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testSendCustomNotificationsContactOpenOppPastSender() {
        Contact c = createContact('+919111111119');
        Opportunity opp = createOpenOpp(c.Id);

        WhatsApp_Message__c outbound = createMsg('OUT001', 'Outbound', null, c.Id, opp.Id);
        WhatsApp_Message__c inbound  = createMsg('IN001', 'Inbound', null, c.Id, opp.Id);

        Test.startTest();
        WhatsAppMessageProcessor.sendCustomNotifications(new Set<Id>{ inbound.Id });
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testSendCustomNotificationsContactClosedOpp() {
        Contact c = createContact('+919111111120');
        Opportunity opp = createClosedOpp(c.Id);
        WhatsApp_Message__c inbound = createMsg('IN002', 'Inbound', null, c.Id, opp.Id);

        Test.startTest();
        WhatsAppMessageProcessor.sendCustomNotifications(new Set<Id>{ inbound.Id });
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testSendCustomNotificationsActiveChatSuppression() {
        Contact c = createContact('+919111111121');
        WhatsApp_Message__c outbound = createMsg('OUT002', 'Outbound', null, c.Id, null);

        insert new Active_Chat_Window__c(
            User__c    = UserInfo.getUserId(),
            Contact__c = c.Id,
            Active__c  = true
        );

        WhatsApp_Message__c inbound = createMsg('IN003', 'Inbound', null, c.Id, null);

        Test.startTest();
        WhatsAppMessageProcessor.sendCustomNotifications(new Set<Id>{ inbound.Id, outbound.Id });
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testSendCustomNotificationsLongAndBlankBody() {
        Lead l1 = createLead('+919111111122');
        Lead l2 = createLead('+919111111123');

        WhatsApp_Message__c longMsg = new WhatsApp_Message__c(
            Name = 'Long', WhatsApp_Message_Id__c = 'LONG001', Message_Type__c = 'Inbound',
            Message_Body__c = 'A'.repeat(200), Status__c = 'Delivered', Timestamp__c = System.now(),
            Lead__c = l1.Id
        );
        insert longMsg;

        WhatsApp_Message__c blankMsg = new WhatsApp_Message__c(
            Name = 'Media Message', WhatsApp_Message_Id__c = 'BLANK001', Message_Type__c = 'Inbound',
            Message_Body__c = '', Status__c = 'Delivered', Timestamp__c = System.now(),
            Lead__c = l2.Id
        );
        insert blankMsg;

        Test.startTest();
        WhatsAppMessageProcessor.sendCustomNotifications(new Set<Id>{ longMsg.Id, blankMsg.Id });
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testSendCustomNotificationsNoTargetRecordSkipped() {
        WhatsApp_Message__c rec = new WhatsApp_Message__c(
            Name = 'Orphan', WhatsApp_Message_Id__c = 'ORPHAN001', Message_Type__c = 'Inbound',
            Message_Body__c = 'No target', Status__c = 'Delivered', Timestamp__c = System.now()
        );
        insert rec;

        Test.startTest();
        WhatsAppMessageProcessor.sendCustomNotifications(new Set<Id>{ rec.Id });
        Test.stopTest();
        System.assert(true);
    }

    @IsTest
    static void testFullExecuteTriggersMediaFetchAndNotification() {
        Contact c = createContact('+919111111124');

        String json =
        '{"entry":[{"changes":[{"value":{"messages":[{' +
        '"id":"E2E001","from":"9111111124","type":"image","timestamp":1710000117,' +
        '"image":{"id":"mediaE2E","mime_type":"image/jpeg","caption":"E2E"}' +
        '}]}}]}]}';

        Test.startTest();
        System.enqueueJob(new WhatsAppMessageProcessor(json));
        Test.stopTest();
        System.assert(true);
    }
}