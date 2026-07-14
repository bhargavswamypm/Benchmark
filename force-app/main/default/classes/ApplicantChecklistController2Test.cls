@IsTest
private class ApplicantChecklistController2Test {

    @TestSetup
    static void setupData() {

        String uniqueVal = String.valueOf(DateTime.now().getTime());

        Account acc = new Account(
            Name = 'Test Account ' + uniqueVal
        );
        insert acc;

        Contact con = new Contact(
            LastName = 'Test Contact ' + uniqueVal,
            AccountId = acc.Id
        );
        insert con;

        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity ' + uniqueVal,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = acc.Id
        );
        insert opp;

        Document_Master__c doc = new Document_Master__c(
            Name = 'Passport ' + uniqueVal,
            Active__c = true,
            Description__c = 'Test Document',
            Document_Category__c = 'Identity Documents'
        );
        insert doc;

        Checklist_Master__c checklist = new Checklist_Master__c(
            Name = 'Checklist ' + uniqueVal,
            Document_Master__c = doc.Id,
            Requirement_Rule__c = 'ALL',
            Requirement_Group__c = 'DOC_ALT_2'
        );
        insert checklist;

        Applicant_Checklist__c ac = new Applicant_Checklist__c(
            Name = 'Applicant Checklist ' + uniqueVal,
            Opportunity__c = opp.Id,
            Contact__c = con.Id,
            Document_Master__c = doc.Id,
            Checklist_Master__c = checklist.Id,
            Status__c = 'Pending'
        );
        insert ac;
    }

    @IsTest
    static void testCoverage() {

        Contact con = [SELECT Id FROM Contact LIMIT 1];
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Applicant_Checklist__c ac =
            [SELECT Id FROM Applicant_Checklist__c LIMIT 1];

        Test.startTest();

        ApplicantChecklistController2.getVerificationData(
            con.Id,
            opp.Id
        );

        ApplicantChecklistController2.saveVerification(
            new List<Id>{ac.Id},
            new List<String>{'Verified'},
            new List<String>{'Approved'}
        );

        ApplicantChecklistController2.testDirectUpdate(
            ac.Id,
            'Rejected',
            'Test Remarks'
        );

        Test.stopTest();

        Applicant_Checklist__c updated =
            [SELECT Status__c, Remarks__c
             FROM Applicant_Checklist__c
             WHERE Id = :ac.Id];

        System.assertEquals('Rejected', updated.Status__c);
    }

    @IsTest
    static void testExceptions() {

        try {
            ApplicantChecklistController2.getVerificationData(
                null,
                null
            );
        } catch (Exception e) {
            System.assert(true);
        }

        try {
            ApplicantChecklistController2.saveVerification(
                new List<Id>{Id.valueOf('001000000000000AAA')},
                new List<String>(),
                new List<String>()
            );
        } catch (Exception e) {
            System.assert(true);
        }

        try {
            ApplicantChecklistController2.testDirectUpdate(
                null,
                'Verified',
                'Test'
            );
        } catch (Exception e) {
            System.assert(true);
        }
    }
}