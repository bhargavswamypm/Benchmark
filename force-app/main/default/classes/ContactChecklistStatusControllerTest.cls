@IsTest
private class ContactChecklistStatusControllerTest {

    @TestSetup
    static void setupData() {

        String uniqueVal = String.valueOf(DateTime.now().getTime());

        Account acc = new Account(
            Name = 'Test Account ' + uniqueVal
        );
        insert acc;

        Contact con1 = new Contact(
            LastName = 'Contact One ' + uniqueVal,
            AccountId = acc.Id
        );
        insert con1;

        Contact con2 = new Contact(
            LastName = 'Contact Two ' + uniqueVal,
            AccountId = acc.Id
        );
        insert con2;

        Opportunity opp = new Opportunity(
            Name = 'Opportunity ' + uniqueVal,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = acc.Id
        );
        insert opp;

        Document_Master__c doc = new Document_Master__c(
            Name = 'Passport ' + uniqueVal,
            Active__c = true,
            Description__c = 'Test',
            Document_Category__c = 'Identity Documents'
        );
        insert doc;

        Checklist_Master__c mandatoryChecklist =
            new Checklist_Master__c(
                Name = 'Mandatory ' + uniqueVal,
                Document_Master__c = doc.Id,
                Requirement_Rule__c = 'ALL'
            );
        insert mandatoryChecklist;

        Checklist_Master__c anyOneChecklist =
            new Checklist_Master__c(
                Name = 'AnyOne ' + uniqueVal,
                Document_Master__c = doc.Id,
                Requirement_Rule__c = 'ANY_ONE',
                Requirement_Group__c = 'GROUP_1'
            );
        insert anyOneChecklist;

        insert new Applicant_Checklist__c(
            Name = 'Mandatory Record',
            Opportunity__c = opp.Id,
            Contact__c = con1.Id,
            Checklist_Master__c = mandatoryChecklist.Id,
            Document_Master__c = doc.Id,
            Status__c = 'Verified'
        );

        insert new Applicant_Checklist__c(
            Name = 'AnyOne Record',
            Opportunity__c = opp.Id,
            Contact__c = con1.Id,
            Checklist_Master__c = anyOneChecklist.Id,
            Document_Master__c = doc.Id,
            Status__c = 'Verified'
        );

        insert new Applicant_Checklist__c(
            Name = 'Incomplete Record',
            Opportunity__c = opp.Id,
            Contact__c = con2.Id,
            Checklist_Master__c = mandatoryChecklist.Id,
            Document_Master__c = doc.Id,
            Status__c = 'Pending'
        );
    }

    @IsTest
    static void testGetContactChecklistStatus() {

        Opportunity opp = [
            SELECT Id
            FROM Opportunity
            LIMIT 1
        ];

        Test.startTest();

        List<ContactChecklistStatusController.ContactChecklistWrapper> result =
            ContactChecklistStatusController.getContactChecklistStatus(
                opp.Id
            );

        Test.stopTest();

        System.assertEquals(2, result.size());

        Boolean foundComplete = false;
        Boolean foundIncomplete = false;

        for(ContactChecklistStatusController.ContactChecklistWrapper w : result){

            if(w.statusLabel == 'Complete'){
                foundComplete = true;
            }

            if(w.statusLabel == 'Incomplete'){
                foundIncomplete = true;
            }
        }

        System.assert(foundComplete);
        System.assert(foundIncomplete);
    }

    @IsTest
    static void testNullOpportunityId() {

        Boolean exceptionThrown = false;

        try {

            ContactChecklistStatusController.getContactChecklistStatus(
                null
            );

        } catch (Exception e) {

            exceptionThrown = true;

        }

        System.assertEquals(true, exceptionThrown);
    }

    @IsTest
    static void testOpportunityWithoutAccount() {

        Opportunity opp = new Opportunity(
            Name = 'No Account Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10)
        );

        insert opp;

        Test.startTest();

        List<ContactChecklistStatusController.ContactChecklistWrapper> result =
            ContactChecklistStatusController.getContactChecklistStatus(
                opp.Id
            );

        Test.stopTest();

        System.assertEquals(0, result.size());
    }

    @IsTest
    static void testOpportunityWithoutContacts() {

        Account acc = new Account(
            Name = 'No Contact Account'
        );
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'No Contact Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10),
            AccountId = acc.Id
        );
        insert opp;

        Test.startTest();

        List<ContactChecklistStatusController.ContactChecklistWrapper> result =
            ContactChecklistStatusController.getContactChecklistStatus(
                opp.Id
            );

        Test.stopTest();

        System.assertEquals(0, result.size());
    }
}