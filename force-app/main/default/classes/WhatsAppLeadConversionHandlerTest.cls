@isTest
private class WhatsAppLeadConversionHandlerTest {

    // ═══════════════════════════════════════════════════════════
    //  HELPERS
    // ═══════════════════════════════════════════════════════════

    // Insert and convert a Lead, return the converted Lead record
    private static Lead createConvertedLead() {
        Lead l = new Lead(
            FirstName = 'Conv',
            LastName  = 'Lead',
            Company   = 'TestCo',
            Phone     = '+919876543210',
            Status    = 'Open - Not Contacted'
        );
        insert l;

        // Use the standard Lead conversion API
        Database.LeadConvert lc = new Database.LeadConvert();
        lc.setLeadId(l.Id);
        lc.setDoNotCreateOpportunity(true);
        lc.setConvertedStatus(
            [SELECT MasterLabel FROM LeadStatus
             WHERE IsConverted = true LIMIT 1].MasterLabel
        );
        Database.LeadConvertResult lcr = Database.convertLead(lc);
        System.assert(lcr.isSuccess(), 'Lead conversion should succeed');

        // Re-query to get ConvertedContactId
        return [SELECT Id, ConvertedContactId
                FROM Lead WHERE Id = :l.Id];
    }

    // Insert a WhatsApp_Message__c linked to a lead
    private static WhatsApp_Message__c insertMessageForLead(Id leadId) {
        WhatsApp_Message__c m = new WhatsApp_Message__c(
            WhatsApp_Message_Id__c = 'wamid.CONV_' + leadId,
            Name                   = 'Test message',
            Message_Type__c        = 'Inbound',
            Status__c              = 'Delivered',
            From_Number__c         = '+919876543210',
            To_Number__c           = '+911234567890',
            Lead__c                = leadId
        );
        insert m;
        return m;
    }

    // ═══════════════════════════════════════════════════════════
    //  TEST 1 — Lead with messages: Contact__c gets populated
    // ═══════════════════════════════════════════════════════════
    // Covers: handle() normal path — msgs found, Contact__c updated
    @isTest
    static void testHandle_MessagesUpdatedWithConvertedContact() {
        Lead converted = createConvertedLead();
        WhatsApp_Message__c msg = insertMessageForLead(converted.Id);

        Test.startTest();
        WhatsAppLeadConversionHandler.handle(
            new List<Lead>{ converted }
        );
        Test.stopTest();

        WhatsApp_Message__c updated = [
            SELECT Contact__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertEquals(
            converted.ConvertedContactId,
            updated.Contact__c,
            'Contact__c should be set to ConvertedContactId'
        );
    }

    // ═══════════════════════════════════════════════════════════
    //  TEST 2 — Lead with no messages: update list is empty, no DML error
    // ═══════════════════════════════════════════════════════════
    // Covers: msgs empty → update runs on empty list (no-op)
    @isTest
    static void testHandle_NoMessages_NoError() {
        Lead converted = createConvertedLead();
        // Intentionally do NOT create any WhatsApp messages for this lead

        Test.startTest();
        WhatsAppLeadConversionHandler.handle(
            new List<Lead>{ converted }
        );
        Test.stopTest();

        System.assertEquals(0,
            [SELECT COUNT() FROM WhatsApp_Message__c
             WHERE Lead__c = :converted.Id],
            'No messages should exist for this lead');
    }

    // ═══════════════════════════════════════════════════════════
    //  TEST 3 — Lead with null ConvertedContactId
    //           (e.g. lead not actually converted or partial data)
    // ═══════════════════════════════════════════════════════════
    // Covers: msg.Contact__c = l.ConvertedContactId where value is null
    @isTest
    static void testHandle_NullConvertedContactId() {
        // Create a plain (not converted) lead
        Lead l = new Lead(
            FirstName = 'Plain',
            LastName  = 'Lead',
            Company   = 'TestCo',
            Phone     = '+919000000001',
            Status    = 'Open - Not Contacted'
        );
        insert l;

        WhatsApp_Message__c msg = insertMessageForLead(l.Id);
        WhatsApp_Message__c updated = [
            SELECT Contact__c
            FROM WhatsApp_Message__c
            WHERE Id = :msg.Id
        ];
        System.assertEquals(null, updated.Contact__c,
            'Contact__c should be null when ConvertedContactId is null');
    }

    // ═══════════════════════════════════════════════════════════
    //  TEST 4 — Multiple leads with multiple messages each
    // ═══════════════════════════════════════════════════════════
    // Covers: the for loop iterating over multiple messages / multiple leads
    @isTest
    static void testHandle_MultipleLeadsAndMessages() {
        Lead conv1 = createConvertedLead();
        // Create a second lead to convert
        Lead l2 = new Lead(
            FirstName = 'Second',
            LastName  = 'Lead',
            Company   = 'TestCo2',
            Phone     = '+919000000002',
            Status    = 'Open - Not Contacted'
        );
        insert l2;
        Database.LeadConvert lc2 = new Database.LeadConvert();
        lc2.setLeadId(l2.Id);
        lc2.setDoNotCreateOpportunity(true);
        lc2.setConvertedStatus(
            [SELECT MasterLabel FROM LeadStatus
             WHERE IsConverted = true LIMIT 1].MasterLabel
        );
        Database.convertLead(lc2);
        Lead conv2 = [SELECT Id, ConvertedContactId FROM Lead WHERE Id = :l2.Id];

        // 2 messages for lead1, 1 for lead2
        WhatsApp_Message__c m1a = insertMessageForLead(conv1.Id);
        WhatsApp_Message__c m1b = insertMessageForLead(conv1.Id);
        WhatsApp_Message__c m2  = insertMessageForLead(conv2.Id);

        Test.startTest();
        WhatsAppLeadConversionHandler.handle(
            new List<Lead>{ conv1, conv2 }
        );
        Test.stopTest();

        Map<Id, WhatsApp_Message__c> results = new Map<Id, WhatsApp_Message__c>([
            SELECT Id, Contact__c
            FROM WhatsApp_Message__c
            WHERE Id IN :new List<Id>{ m1a.Id, m1b.Id, m2.Id }
        ]);

        System.assertEquals(conv1.ConvertedContactId,
            results.get(m1a.Id).Contact__c, 'Lead1 msg1 contact');
        System.assertEquals(conv1.ConvertedContactId,
            results.get(m1b.Id).Contact__c, 'Lead1 msg2 contact');
        System.assertEquals(conv2.ConvertedContactId,
            results.get(m2.Id).Contact__c,  'Lead2 msg contact');
    }
}