@IsTest
private class ApplicantChecklistControllerTest {

    @TestSetup
    static void setupData() {

        Account acc = new Account(
            Name = 'Test Account'
        );
        insert acc;

        Contact con = new Contact(
            LastName = 'Test Contact',
            AccountId = acc.Id
        );
        insert con;

        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = acc.Id
        );
        insert opp;

        Document_Master__c doc = new Document_Master__c(
            Name = 'Passport'
        );
        insert doc;

        Checklist_Master__c checklist = new Checklist_Master__c(
            Name = 'Passport Checklist',
            Document_Master__c = doc.Id,
            Requirement_Rule__c = 'ALL',
            Requirement_Group__c = 'DOC_ALT_2'
        );
        insert checklist;

        Applicant_Checklist__c applicantChecklist =
            new Applicant_Checklist__c(
                Name = 'Passport',
                Opportunity__c = opp.Id,
                Contact__c = con.Id,
                Document_Master__c = doc.Id,
                Checklist_Master__c = checklist.Id,
                Status__c = 'Pending'
            );

        insert applicantChecklist;
    }

    @IsTest
    static void testGetVerificationData() {

        Contact con = [
            SELECT Id
            FROM Contact
            LIMIT 1
        ];

        Test.startTest();

        List<ApplicantChecklistController.OpportunityChecklistWrapper> result =
            ApplicantChecklistController.getVerificationData(con.Id);

        Test.stopTest();

        System.assertEquals(1, result.size());
        System.assertEquals(1, result[0].items.size());

        ApplicantChecklistController.ChecklistItemWrapper item =
            result[0].items[0];

        System.assertEquals('Passport', item.documentName);
        System.assertEquals('Pending', item.status);
        System.assertEquals(2, item.groupNumber);
    }

    @IsTest
    static void testGetVerificationData_NullContact() {

        Boolean exceptionThrown = false;

        try {
            ApplicantChecklistController.getVerificationData(null);
        } catch (Exception e) {
            exceptionThrown = true;
        }

        System.assertEquals(true, exceptionThrown);
    }

    @IsTest
    static void testSaveVerification() {

        Applicant_Checklist__c record = [
            SELECT Id
            FROM Applicant_Checklist__c
            LIMIT 1
        ];

        Test.startTest();

        ApplicantChecklistController.saveVerification(
            new List<Id>{ record.Id },
            new List<String>{ 'Verified' },
            new List<String>{ 'Approved' }
        );

        Test.stopTest();

        Applicant_Checklist__c updated = [
            SELECT Status__c,
                   Remarks__c,
                   Reviewed_By__c,
                   Reviewed_Date__c
            FROM Applicant_Checklist__c
            WHERE Id = :record.Id
        ];

        System.assertEquals('Verified', updated.Status__c);
        System.assertEquals('Approved', updated.Remarks__c);
        System.assertNotEquals(null, updated.Reviewed_By__c);
        System.assertNotEquals(null, updated.Reviewed_Date__c);
    }

    @IsTest
    static void testSaveVerificationEmptyList() {

        Test.startTest();

        ApplicantChecklistController.saveVerification(
            new List<Id>(),
            new List<String>(),
            new List<String>()
        );

        Test.stopTest();

        System.assert(true);
    }

    @IsTest
    static void testSaveVerificationMismatchException() {

        Applicant_Checklist__c record = [
            SELECT Id
            FROM Applicant_Checklist__c
            LIMIT 1
        ];

        Boolean exceptionThrown = false;

        try {

            ApplicantChecklistController.saveVerification(
                new List<Id>{ record.Id },
                new List<String>{ 'Verified' },
                new List<String>()
            );

        } catch (Exception e) {
            exceptionThrown = true;
        }

        System.assertEquals(true, exceptionThrown);
    }

    @IsTest
    static void testDirectUpdate() {

        Applicant_Checklist__c record = [
            SELECT Id
            FROM Applicant_Checklist__c
            LIMIT 1
        ];

        Test.startTest();

        ApplicantChecklistController.testDirectUpdate(
            record.Id,
            'Rejected',
            'Invalid Document'
        );

        Test.stopTest();

        Applicant_Checklist__c updated = [
            SELECT Status__c,
                   Remarks__c
            FROM Applicant_Checklist__c
            WHERE Id = :record.Id
        ];

        System.assertEquals(
            'Rejected',
            updated.Status__c
        );

        System.assertEquals(
            'Invalid Document',
            updated.Remarks__c
        );
    }

    @IsTest
    static void testDirectUpdateNullId() {

        Boolean exceptionThrown = false;

        try {

            ApplicantChecklistController.testDirectUpdate(
                null,
                'Verified',
                'Test'
            );

        } catch (Exception e) {
            exceptionThrown = true;
        }

        System.assertEquals(true, exceptionThrown);
    }
}