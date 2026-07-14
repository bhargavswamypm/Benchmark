@isTest
private class FollowUpEmailSenderTest {

    // ── Helpers ──────────────────────────────────────────────────────────────

    private static User createTestUser(String lastName) {
    Profile p = [SELECT Id FROM Profile 
                 WHERE UserType = 'Standard' 
                 LIMIT 1];
    
    Long ts = DateTime.now().getTime();
    String unique = lastName.toLowerCase() + ts;
    
    return new User(
        FirstName         = 'Test',
        LastName          = lastName,
        Email             = unique + '@testorg.com',
        Username          = unique + '@testorg.example.com',
        Alias             = unique.left(8),
        TimeZoneSidKey    = 'America/New_York',
        LocaleSidKey      = 'en_US',
        EmailEncodingKey  = 'UTF-8',
        LanguageLocaleKey = 'en_US',   // ← was 'en', must be 'en_US'
        ProfileId         = p.Id
    );
}

    private static Lead buildLead(Id ownerId, String firstName, String lastName,
                              String company, String phone) {
    Long ts = DateTime.now().getTime();
    return new Lead(
        FirstName = firstName,
        LastName  = lastName,
        Company   = String.isNotBlank(company) ? company : 'Test Co',
        Phone     = phone,
        Email     = firstName.toLowerCase() + ts + '@testlead.example.com',
        OwnerId   = ownerId,
        Status    = 'Open - Not Contacted'
    );
}

    // ── Test Setup ────────────────────────────────────────────────────────────

    @TestSetup
    static void makeData() {
        // Insert users one at a time to avoid bulk validation issues
        User u1 = createTestUser('SmithFUE');
        insert u1;
        
        User u2 = createTestUser('JonesFUE');
        insert u2;
    }

    // ── Tests ─────────────────────────────────────────────────────────────────

    @isTest
    static void testSingleOwnerMultipleLeads() {
        User owner = [SELECT Id, Email FROM User 
                      WHERE LastName = 'SmithFUE' LIMIT 1];

        List<Lead> leads = new List<Lead>{
            buildLead(owner.Id, 'Alice', 'Brown',  'Acme Corp', '555-1234'),
            buildLead(owner.Id, 'Bob',   'Davis',  null,        null),
            buildLead(owner.Id, 'Carol', 'Taylor', 'Beta Inc',  null)
        };
        insert leads;

        Test.startTest();
        FollowUpEmailSender.sendEmails(new List<List<Lead>>{ leads });
        Integer emailsSent = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(1, emailsSent,
            'Expected exactly one sendEmail invocation for a single owner.');
    }

    @isTest
    static void testMultipleOwners() {
        User owner1 = [SELECT Id FROM User WHERE LastName = 'SmithFUE' LIMIT 1];
        User owner2 = [SELECT Id FROM User WHERE LastName = 'JonesFUE' LIMIT 1];

        List<Lead> leads = new List<Lead>{
            buildLead(owner1.Id, 'Dave',  'Evans',  'Corp A', '555-0001'),
            buildLead(owner2.Id, 'Eve',   'Foster', 'Corp B', '555-0002'),
            buildLead(owner2.Id, 'Frank', 'Grant',  'Corp C', null)
        };
        insert leads;

        Test.startTest();
        FollowUpEmailSender.sendEmails(new List<List<Lead>>{ leads });
        Integer emailsSent = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(1, emailsSent,
            'Expected one sendEmail invocation (all messages batched into one call).');
    }

    @isTest
    static void testLeadWithNoOptionalFields() {
        User owner = [SELECT Id FROM User WHERE LastName = 'SmithFUE' LIMIT 1];

        List<Lead> leads = new List<Lead>{
            buildLead(owner.Id, 'Grace', 'Hill', null, null)
        };
        insert leads;

        Test.startTest();
        Boolean exceptionThrown = false;
        try {
            FollowUpEmailSender.sendEmails(new List<List<Lead>>{ leads });
        } catch (Exception e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(!exceptionThrown,
            'No exception should be thrown when Company and Phone are blank.');
    }

    @isTest
    static void testEmptyLeadList() {
        Test.startTest();
        FollowUpEmailSender.sendEmails(new List<List<Lead>>{ new List<Lead>() });
        Integer emailsSent = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(0, emailsSent,
            'No emails should be sent when the lead list is empty.');
    }

    @isTest
    static void testInvocableMethodSignature() {
        User owner = [SELECT Id FROM User WHERE LastName = 'SmithFUE' LIMIT 1];

        List<Lead> leads = new List<Lead>{
            buildLead(owner.Id, 'Hank', 'Irving', 'Sig Corp', null)
        };
        insert leads;

        Test.startTest();
        FollowUpEmailSender.sendEmails(new List<List<Lead>>{ leads });
        Test.stopTest();

        System.assert(true, 'InvocableMethod executed without errors.');
    }
}