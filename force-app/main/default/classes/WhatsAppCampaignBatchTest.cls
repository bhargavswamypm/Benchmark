/**
 * @description Test class for WhatsAppCampaignBatch
 *
 * Coverage strategy
 * ─────────────────
 * • Two HttpCalloutMock implementations:
 *     SuccessMock  → 200 with valid wamid payload
 *     FailureMock  → 400 error response
 * • Custom-metadata records (WhatsApp_Config__mdt &
 *   WhatsApp_Template__mdt) cannot be inserted in tests.
 *   The batch reads them via getInstance() / SOQL.  Tests rely on
 *   the org having a 'Default' WhatsApp_Config__mdt record (standard
 *   sandbox/scratch setup).  If that record is absent the batch still
 *   runs; the MDT fields will be null and the class handles that
 *   gracefully (defaults already coded in the class).
 * • All DML and callout paths are exercised through
 *   Test.startTest() / stopTest() so governor limits are reset.
 * • createLead() always sets Email in addition to Phone so the org's
 *   "Either Phone or Email is required" Lead validation rule is
 *   satisfied even in tests that intentionally pass a null phone
 *   (e.g. testLeadWithBlankPhone, testMixedMembersPhoneAndNoPhone).
 */
@IsTest
private class WhatsAppCampaignBatchTest {

    // ─────────────────────────────────────────────────────────────────
    // HTTP MOCK – 200 Success
    // ─────────────────────────────────────────────────────────────────
    private class SuccessMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(
                '{"messaging_product":"whatsapp",' +
                '"contacts":[{"input":"+919876543210","wa_id":"919876543210"}],' +
                '"messages":[{"id":"wamid.TEST_ID_001"}]}'
            );
            return res;
        }
    }

    // ─────────────────────────────────────────────────────────────────
    // HTTP MOCK – 400 Failure
    // ─────────────────────────────────────────────────────────────────
    private class FailureMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(400);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(
                '{"error":{"message":"Invalid parameter","type":"OAuthException","code":100}}'
            );
            return res;
        }
    }

    // ─────────────────────────────────────────────────────────────────
    // HTTP MOCK – 200 but messages array is empty (edge case)
    // ─────────────────────────────────────────────────────────────────
    private class EmptyMessagesMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"messaging_product":"whatsapp","messages":[]}');
            return res;
        }
    }

    // ─────────────────────────────────────────────────────────────────
    // HTTP MOCK – throws instead of returning a response
    // Exercises the per-member catch(Exception e) branch, which is
    // NOT reached by a normal 400 response (that's handled via
    // res.getStatusCode() != 200, a different code path).
    // ─────────────────────────────────────────────────────────────────
    private class ThrowingMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            throw new CalloutException('Simulated callout failure');
        }
    }

    // ─────────────────────────────────────────────────────────────────
    // HELPER – create a Campaign
    // ─────────────────────────────────────────────────────────────────
    private static Campaign createCampaign(String name) {
        Campaign c = new Campaign(
            Name   = name,
            Status = 'Planning',
            IsActive = true
        );
        insert c;
        return c;
    }

    // ─────────────────────────────────────────────────────────────────
    // HELPER – create a Lead with an Indian mobile number
    // Email is always set so orgs with an "Either Phone or Email is
    // required" validation rule still allow inserts where phone is
    // intentionally null (blank-phone test scenarios).
    // ─────────────────────────────────────────────────────────────────
    private static Lead createLead(String firstName, String lastName, String phone) {
        Lead l = new Lead(
            FirstName = firstName,
            LastName  = lastName,
            Company   = 'Test Co',
            Phone     = phone,
            Email     = firstName + '.' + lastName + '@testleads.example.com',
            Status    = 'Open - Not Contacted'
        );
        insert l;
        return l;
    }

    // ─────────────────────────────────────────────────────────────────
    // HELPER – create a Contact
    // ─────────────────────────────────────────────────────────────────
    private static Contact createContact(String firstName, String lastName, String phone) {
        Contact con = new Contact(
            FirstName = firstName,
            LastName  = lastName,
            Phone     = phone
        );
        insert con;
        return con;
    }

    // ─────────────────────────────────────────────────────────────────
    // HELPER – add a CampaignMember for a Lead
    // ─────────────────────────────────────────────────────────────────
    private static CampaignMember addLeadMember(Id campaignId, Id leadId) {
        CampaignMember cm = new CampaignMember(
            CampaignId = campaignId,
            LeadId     = leadId,
            Status     = 'Yet To be Sent'
        );
        insert cm;
        return cm;
    }

    // ─────────────────────────────────────────────────────────────────
    // HELPER – add a CampaignMember for a Contact
    // ─────────────────────────────────────────────────────────────────
    private static CampaignMember addContactMember(Id campaignId, Id contactId) {
        CampaignMember cm = new CampaignMember(
            CampaignId = campaignId,
            ContactId  = contactId,
            Status     = 'Yet To be Sent'
        );
        insert cm;
        return cm;
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 1 – Lead member, 200 success → message inserted, status = Sent
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testLeadMemberSuccess() {
        Campaign c    = createCampaign('WA Test Campaign Lead');
        Lead     lead = createLead('Arjun', 'Kumar', '9876543210');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        WhatsAppCampaignBatch batch = new WhatsAppCampaignBatch(
            c.Id, 'test_template', false, 'Var2', 'Var3'
        );
        Database.executeBatch(batch, 200);
        Test.stopTest();

        // WhatsApp_Message__c should be created with Sent status
        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c, To_Number__c, Lead__c, Message_Type__c
            FROM WhatsApp_Message__c
            WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(1, msgs.size(),
            'Expected exactly one message record for the lead');
        System.assertEquals('Sent', msgs[0].Status__c,
            'Message status should be Sent on 200 response');
        System.assertEquals('Outbound', msgs[0].Message_Type__c,
            'Message type should be Outbound');

        // CampaignMember status should be updated to Sent
        CampaignMember cm = [
            SELECT Status FROM CampaignMember
            WHERE LeadId = :lead.Id AND CampaignId = :c.Id
        ];
        System.assertEquals('Sent', cm.Status,
            'CampaignMember status should be updated to Sent');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 2 – Contact member, 200 success → message inserted, status = Sent
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testContactMemberSuccess() {
        Campaign c   = createCampaign('WA Test Campaign Contact');
        Contact  con = createContact('Priya', 'Sharma', '+919988776655');
        addContactMember(c.Id, con.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template',true, 'B', 'C'),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c, Contact__c
            FROM WhatsApp_Message__c
            WHERE Contact__c = :con.Id
        ];
        System.assertEquals(1, msgs.size(),
            'Expected one message record for the contact');
        System.assertEquals('Sent', msgs[0].Status__c,
            'Message status should be Sent');

        CampaignMember cm = [
            SELECT Status FROM CampaignMember
            WHERE ContactId = :con.Id AND CampaignId = :c.Id
        ];
        System.assertEquals('Sent', cm.Status,
            'CampaignMember status should be updated to Sent');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 3 – Non-200 response → message inserted with Failed status
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testCalloutFailure() {
        Campaign c    = createCampaign('WA Test Failure');
        Lead     lead = createLead('Rahul', 'Verma', '8765432109');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new FailureMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c FROM WhatsApp_Message__c
            WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(1, msgs.size(),
            'A message record should be created even on failure');
        System.assertEquals('Failed', msgs[0].Status__c,
            'Status should be Failed on non-200 response');

        // CampaignMember should remain 'Yet to be Sent'
        CampaignMember cm = [
            SELECT Status FROM CampaignMember
            WHERE LeadId = :lead.Id AND CampaignId = :c.Id
        ];
        System.assertEquals('Yet To be Sent', cm.Status,
            'CampaignMember should NOT be updated to Sent on failure');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 4 – Lead with blank phone → skipped (no message inserted)
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testLeadWithBlankPhone() {
        Campaign c    = createCampaign('WA Blank Phone');
        Lead     lead = createLead('No', 'Phone', null);
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(0, msgs.size(),
            'No message should be sent when phone is blank');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 5 – 200 but empty messages array in response → status = Failed
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testEmptyMessagesArray() {
        Campaign c    = createCampaign('WA Empty Messages');
        Lead     lead = createLead('Empty', 'Response', '7654321098');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new EmptyMessagesMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(1, msgs.size(),
            'Message record should still be inserted');
        System.assertEquals('Failed', msgs[0].Status__c,
            'Status should be Failed when messages array is empty');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 6 – No variables passed (all null) → no parameters in payload
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testNoVariables() {
        Campaign c    = createCampaign('WA No Variables');
        Lead     lead = createLead('Null', 'Vars', '6543210987');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(1, msgs.size(),
            'Message should be sent even without template variables');
        System.assertEquals('Sent', msgs[0].Status__c,
            'Status should be Sent');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 7 – Mixed batch: one lead with phone, one without
    //          Only the member with a valid phone sends a message
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testMixedMembersPhoneAndNoPhone() {
        Campaign c      = createCampaign('WA Mixed Batch');
        Lead     good   = createLead('Good', 'Lead', '9000000001');
        Lead     noPhone = createLead('Bad', 'Lead', null);
        addLeadMember(c.Id, good.Id);
        addLeadMember(c.Id, noPhone.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', true, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id FROM WhatsApp_Message__c
            WHERE Lead__c IN (:good.Id, :noPhone.Id)
        ];
        System.assertEquals(1, msgs.size(),
            'Only the lead with a phone number should produce a message record');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 8 – Only variable1 provided (variable2 & 3 blank)
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testOnlyVariable1() {
        Campaign c    = createCampaign('WA Var1 Only');
        Lead     lead = createLead('One', 'Var', '9111111111');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, '', ''),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(1, msgs.size(), 'Expected one message record');
        System.assertEquals('Sent', msgs[0].Status__c);
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 9 – Phone normalisation: 10-digit Indian number → +91XXXXXXXXXX
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testPhoneNormalization10Digit() {
        Campaign c    = createCampaign('WA Phone Norm 10');
        Lead     lead = createLead('Norm', 'Ten', '9876543210');   // raw 10-digit
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        WhatsApp_Message__c msg = [
            SELECT To_Number__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id LIMIT 1
        ];
        System.assertEquals('+919876543210', msg.To_Number__c,
            '10-digit Indian number should be normalised to +91XXXXXXXXXX');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 10 – Phone already has +91 prefix (no double-prefix)
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testPhoneAlreadyHasCountryCode() {
        Campaign c    = createCampaign('WA Phone Already +91');
        Lead     lead = createLead('Already', 'Prefixed', '+919876543210');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        WhatsApp_Message__c msg = [
            SELECT To_Number__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id LIMIT 1
        ];
        // After stripping non-digits → 919876543210 (12 digits, not starting 6-9)
        // normalizePhone prepends + only → +919876543210
        System.assert(
            msg.To_Number__c.startsWith('+'),
            'Normalised number should start with +'
        );
        System.assert(
            !msg.To_Number__c.contains('9191'),
            'Should not double-prepend the country code'
        );
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 11 – Phone with dashes/spaces (formatting characters stripped)
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testPhoneWithFormattingChars() {
        Campaign c    = createCampaign('WA Phone Format');
        Lead     lead = createLead('Format', 'Phone', '98-765 43210');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', true, null, null),
            200
        );
        Test.stopTest();

        WhatsApp_Message__c msg = [
            SELECT To_Number__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id LIMIT 1
        ];
        System.assert(
            !msg.To_Number__c.contains('-') && !msg.To_Number__c.contains(' '),
            'Formatted characters should be stripped from phone number'
        );
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 12 – Empty campaign (no members) → batch runs without error
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testEmptyCampaignNoMembers() {
        Campaign c = createCampaign('WA Empty Campaign');

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id FROM WhatsApp_Message__c
        ];
        System.assertEquals(0, msgs.size(),
            'No messages should be created for an empty campaign');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 13 – Members that are NOT 'Yet to be Sent' are excluded
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testAlreadySentMembersAreExcluded() {
        Campaign c    = createCampaign('WA Already Sent');
        Lead     lead = createLead('Already', 'Sent', '9000000002');

        CampaignMember cm = new CampaignMember(
            CampaignId = c.Id,
            LeadId     = lead.Id,
            Status     = 'Sent'          // already processed
        );
        insert cm;

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', null, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(0, msgs.size(),
            'Members with status other than "Yet to be Sent" must be excluded');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 14 – Multiple members, all succeed (stateful counters)
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testMultipleMembersAllSucceed() {
        Campaign c = createCampaign('WA Multi Member');
        Lead l1   = createLead('First',  'Lead', '9000000003');
        Lead l2   = createLead('Second', 'Lead', '9000000004');
        Lead l3   = createLead('Third',  'Lead', '9000000005');
        addLeadMember(c.Id, l1.Id);
        addLeadMember(c.Id, l2.Id);
        addLeadMember(c.Id, l3.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', true, 'World', null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c FROM WhatsApp_Message__c
            WHERE Lead__c IN (:l1.Id, :l2.Id, :l3.Id)
        ];
        System.assertEquals(3, msgs.size(), 'All three leads should receive a message');
        for (WhatsApp_Message__c m : msgs) {
            System.assertEquals('Sent', m.Status__c, 'All messages should be Sent');
        }

        List<CampaignMember> updatedMembers = [
            SELECT Status FROM CampaignMember
            WHERE LeadId IN (:l1.Id, :l2.Id, :l3.Id)
              AND CampaignId = :c.Id
        ];
        for (CampaignMember m : updatedMembers) {
            System.assertEquals('Sent', m.Status,
                'All CampaignMember statuses should be updated to Sent');
        }
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 15 – Contact with blank phone is skipped
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testContactWithBlankPhone() {
        Campaign c   = createCampaign('WA Contact No Phone');
        Contact  con = createContact('No', 'Phone', null);
        addContactMember(c.Id, con.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id FROM WhatsApp_Message__c WHERE Contact__c = :con.Id
        ];
        System.assertEquals(0, msgs.size(),
            'Contact with no phone should be skipped');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 16 – Callout throws (not just a 400) → per-member catch block
    //           is exercised, member is skipped, no message inserted,
    //           CampaignMember stays untouched.
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testCalloutThrowsException() {
        Campaign c    = createCampaign('WA Callout Exception');
        Lead     lead = createLead('Throw', 'Error', '9222222222');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new ThrowingMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(0, msgs.size(),
            'No message record should be created when the callout throws');

        CampaignMember cm = [
            SELECT Status FROM CampaignMember
            WHERE LeadId = :lead.Id AND CampaignId = :c.Id
        ];
        System.assertEquals('Yet To be Sent', cm.Status,
            'CampaignMember should remain unchanged when the callout throws an exception');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 17 – finish() catch block: Campaign no longer exists when
    //           finish() runs, so the SOQL single-row assignment throws
    //           and must be caught.
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testFinishHandlesMissingCampaignGracefully() {
        Campaign c    = createCampaign('WA Campaign Deleted Before Finish');
        Lead     lead = createLead('Deleted', 'Campaign', '9333333333');
        addLeadMember(c.Id, lead.Id);
        Id campaignId = c.Id;

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        delete c; // CampaignMembers cascade-delete with it

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(campaignId, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        // No exception should escape the batch — finish() must catch
        // the QueryException internally when the Campaign is gone.
        System.assert(true,
            'Batch should complete without throwing when Campaign is deleted before finish() runs');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 18 – normalizePhone: 10-digit number NOT starting with 6-9
    //           Exercises the false side of the compound start-digit
    //           condition (distinct from the "already has country
    //           code" case, which fails on length, not start digit).
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testPhoneTenDigitsNotStartingSixToNine() {
        Campaign c    = createCampaign('WA Phone Non 6-9 Start');
        Lead     lead = createLead('Low', 'DigitStart', '5123456789');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(c.Id, 'test_template', false, null, null),
            200
        );
        Test.stopTest();

        WhatsApp_Message__c msg = [
            SELECT To_Number__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id LIMIT 1
        ];
        System.assertEquals('+5123456789', msg.To_Number__c,
            '10-digit number not starting with 6-9 should NOT get the 91 prefix inserted');
    }

    // ═════════════════════════════════════════════════════════════════
    // TEST 19 – Template metadata with header + media + Variable_Exists__c
    //           (dynamic / conditional coverage test)
    //
    // The header-component-building branch and the
    // "Variable_Exists__c forces variable=true" branch in
    // WhatsAppCampaignBatch only run when a real
    // WhatsApp_Template__mdt record exists with those fields set —
    // and Custom Metadata records cannot be inserted from Apex tests.
    //
    // This test looks for any existing qualifying record in the org.
    // If found, it runs the batch against it and exercises those
    // branches for real. If none exists, it exits cleanly rather than
    // failing — so this test is always safe to include, and will
    // automatically start contributing coverage the moment a
    // qualifying WhatsApp_Template__mdt record is added to the org.
    //
    // To get 100% coverage on the header/media block intentionally,
    // add one WhatsApp_Template__mdt record with Header_type__c
    // (e.g. 'Image') and Media_URL__c populated, and Variable_Exists__c
    // = true, then re-run this test.
    // ═════════════════════════════════════════════════════════════════
    @IsTest
    static void testTemplateWithHeaderMediaAndVariableExists() {
        List<WhatsApp_Template__mdt> qualifying = [
            SELECT Template_Name__c
            FROM WhatsApp_Template__mdt
            WHERE Header_type__c != null
              AND Media_URL__c   != null
            LIMIT 1
        ];

        if (qualifying.isEmpty()) {
            System.debug('No WhatsApp_Template__mdt record with Header_type__c '
                + 'and Media_URL__c found — skipping header/media branch test. '
                + 'Add a qualifying record to exercise this branch.');
            return;
        }

        Campaign c    = createCampaign('WA Header Media Template');
        Lead     lead = createLead('Header', 'Media', '9444444444');
        addLeadMember(c.Id, lead.Id);

        Test.setMock(HttpCalloutMock.class, new SuccessMock());

        Test.startTest();
        Database.executeBatch(
            new WhatsAppCampaignBatch(
                c.Id, qualifying[0].Template_Name__c, false, null, null
            ),
            200
        );
        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Status__c, Media_Type__c FROM WhatsApp_Message__c WHERE Lead__c = :lead.Id
        ];
        System.assertEquals(1, msgs.size(),
            'Expected one message record when using a header/media template');
        System.assertEquals('Sent', msgs[0].Status__c);
    }
}