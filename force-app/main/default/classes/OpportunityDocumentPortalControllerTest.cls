@isTest
private class OpportunityDocumentPortalControllerTest {

    @TestSetup
    static void setup() {

        Account acc1 = new Account(Name = 'Primary Test Account');
        Account acc2 = new Account(Name = 'Mismatched Test Account');
        insert new List<Account>{ acc1, acc2 };

        Contact con1 = new Contact(
            FirstName = 'Jane',
            LastName = 'Applicant',
            Email = 'jane.applicant@example.com',
            AccountId = acc1.Id
        );
        insert con1;

        Opportunity opp1 = new Opportunity(
            Name = 'Primary Test Opportunity',
            StageName = 'Documents Requested',
            CloseDate = Date.today().addMonths(1),
            AccountId = acc1.Id
        );
        Opportunity oppMismatch = new Opportunity(
            Name = 'Mismatched Test Opportunity',
            StageName = 'Documents Requested',
            CloseDate = Date.today().addMonths(1),
            AccountId = acc2.Id
        );
        insert new List<Opportunity>{ opp1, oppMismatch };

        Document_Master__c dm1 = new Document_Master__c(
            Name = 'Passport',
            Document_Category__c = 'Identity Documents'
        );
        insert dm1;

        List<Checklist_Master__c> checklistMasters = new List<Checklist_Master__c>{
            new Checklist_Master__c(
                Requirement_Rule__c = 'ALL',
                Requirement_Group__c = null
            ),
            new Checklist_Master__c(
                Requirement_Rule__c = 'ALL',
                Requirement_Group__c = 'GROUP_NO_ALT'
            ),
            new Checklist_Master__c(
                Requirement_Rule__c = 'ANY_ONE',
                Requirement_Group__c = 'GROUP_ALT_2'
            ),
            new Checklist_Master__c(
                Requirement_Rule__c = 'ANY_ONE',
                Requirement_Group__c = 'GROUP_ALT_2_ALT_3'
            ),
            new Checklist_Master__c(
                Requirement_Rule__c = 'ANY_ONE',
                Requirement_Group__c = 'GROUP_ALT_abc'
            )
        };
        insert checklistMasters;

        List<Applicant_Checklist__c> applicantChecklists = new List<Applicant_Checklist__c>();
        for (Checklist_Master__c cm : checklistMasters) {
            applicantChecklists.add(new Applicant_Checklist__c(
                Contact__c = con1.Id,
                Opportunity__c = opp1.Id,
                Document_Master__c = dm1.Id,
                Checklist_Master__c = cm.Id,
                Status__c = 'Pending'
            ));
        }
        insert applicantChecklists;

        List<Portal_Access__c> portalAccessRecords = new List<Portal_Access__c>{
            new Portal_Access__c(
                Access_Token__c = 'TOKEN_ACTIVE',
                Contact__c = con1.Id,
                Opportunity__c = opp1.Id,
                Status__c = 'Active',
                Expiry_Date__c = Datetime.now().addDays(30)
            ),
            new Portal_Access__c(
                Access_Token__c = 'TOKEN_CANCELLED',
                Contact__c = con1.Id,
                Opportunity__c = opp1.Id,
                Status__c = 'Cancelled',
                Expiry_Date__c = Datetime.now().addDays(30)
            ),
            new Portal_Access__c(
                Access_Token__c = 'TOKEN_EXPIRED',
                Contact__c = con1.Id,
                Opportunity__c = opp1.Id,
                Status__c = 'Active',
                Expiry_Date__c = Datetime.now().addDays(-1)
            ),
            new Portal_Access__c(
                Access_Token__c = 'TOKEN_MISMATCH',
                Contact__c = con1.Id,
                Opportunity__c = oppMismatch.Id,
                Status__c = 'Active',
                Expiry_Date__c = Datetime.now().addDays(30)
            )
        };
        insert portalAccessRecords;
    }

    // ---------- savePortalVerification ----------

    @isTest
    static void testSavePortalVerification_NullRequestThrows() {
        Boolean threw = false;
        Test.startTest();
        try {
            OpportunityDocumentPortalController.savePortalVerification(null);
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Expected an AuraHandledException for a null request');
    }

    @isTest
    static void testSavePortalVerification_DeleteFilesOnly() {
        Applicant_Checklist__c ac = [SELECT Id FROM Applicant_Checklist__c LIMIT 1];

        ContentVersion cv = new ContentVersion(
            Title = 'DeleteMe',
            PathOnClient = 'DeleteMe.pdf',
            VersionData = Blob.valueOf('temp file content'),
            FirstPublishLocationId = ac.Id
        );
        insert cv;

        Id contentDocumentId = [
            SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id
        ].ContentDocumentId;

        PortalSaveRequest request = new PortalSaveRequest();
        request.filesToDelete = new List<Id>{ contentDocumentId };

        Test.startTest();
        OpportunityDocumentPortalController.savePortalVerification(request);
        Test.stopTest();

        List<ContentDocument> remaining = [
            SELECT Id FROM ContentDocument WHERE Id = :contentDocumentId
        ];
        System.assertEquals(0, remaining.size(), 'Expected the ContentDocument to be deleted');
    }

    @isTest
    static void testSavePortalVerification_UpdateChecklistOnly() {
        Applicant_Checklist__c ac = [SELECT Id FROM Applicant_Checklist__c LIMIT 1];

        ChecklistUpdate cu = new ChecklistUpdate();
        cu.applicantChecklistId = ac.Id;
        cu.status = 'Verified';
        cu.remarks = 'Looks good';

        PortalSaveRequest request = new PortalSaveRequest();
        request.checklistItems = new List<ChecklistUpdate>{ cu };

        Test.startTest();
        OpportunityDocumentPortalController.savePortalVerification(request);
        Test.stopTest();

        Applicant_Checklist__c updated = [
            SELECT Status__c, Remarks__c FROM Applicant_Checklist__c WHERE Id = :ac.Id
        ];
        System.assertEquals('Verified', updated.Status__c);
        System.assertEquals('Looks good', updated.Remarks__c);
    }

    @isTest
    static void testSavePortalVerification_DeleteAndUpdateTogether() {
        List<Applicant_Checklist__c> acList = [SELECT Id FROM Applicant_Checklist__c LIMIT 2];

        ContentVersion cv = new ContentVersion(
            Title = 'DeleteMeToo',
            PathOnClient = 'DeleteMeToo.pdf',
            VersionData = Blob.valueOf('more temp content'),
            FirstPublishLocationId = acList[0].Id
        );
        insert cv;

        Id contentDocumentId = [
            SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id
        ].ContentDocumentId;

        ChecklistUpdate cu = new ChecklistUpdate();
        cu.applicantChecklistId = acList[1].Id;
        cu.status = 'Rejected';
        cu.remarks = 'Missing signature';

        PortalSaveRequest request = new PortalSaveRequest();
        request.filesToDelete = new List<Id>{ contentDocumentId };
        request.checklistItems = new List<ChecklistUpdate>{ cu };

        Test.startTest();
        OpportunityDocumentPortalController.savePortalVerification(request);
        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT COUNT() FROM ContentDocument WHERE Id = :contentDocumentId],
            'Expected the ContentDocument to be deleted'
        );

        Applicant_Checklist__c updated = [
            SELECT Status__c, Remarks__c FROM Applicant_Checklist__c WHERE Id = :acList[1].Id
        ];
        System.assertEquals('Rejected', updated.Status__c);
        System.assertEquals('Missing signature', updated.Remarks__c);
    }

    @isTest
    static void testSavePortalVerification_EmptyCollectionsIsNoOp() {
        PortalSaveRequest request = new PortalSaveRequest();
        request.filesToDelete = new List<Id>();
        request.checklistItems = new List<ChecklistUpdate>();

        Test.startTest();
        OpportunityDocumentPortalController.savePortalVerification(request);
        Test.stopTest();

        System.assert(true, 'Empty collections should be handled without error');
    }

    // ---------- getChecklist ----------

    @isTest
    static void testGetChecklist_NullContactIdThrows() {
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Primary Test Opportunity' LIMIT 1];
        Boolean threw = false;
        try {
            OpportunityDocumentPortalController.getChecklist(null, opp.Id);
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assert(threw, 'Expected an AuraHandledException when contactId is null');
    }

    @isTest
    static void testGetChecklist_NullOpportunityIdThrows() {
        Contact con = [SELECT Id FROM Contact LIMIT 1];
        Boolean threw = false;
        try {
            OpportunityDocumentPortalController.getChecklist(con.Id, null);
        } catch (AuraHandledException e) {
            threw = true;
        }
        System.assert(threw, 'Expected an AuraHandledException when opportunityId is null');
    }

    @isTest
    static void testGetChecklist_SuccessCoversAllGroupNumberBranches() {
        Contact con = [SELECT Id FROM Contact LIMIT 1];
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Primary Test Opportunity' LIMIT 1];

        Test.startTest();
        List<OpportunityDocumentPortalController.DocumentChecklistResponse> results =
            OpportunityDocumentPortalController.getChecklist(con.Id, opp.Id);
        Test.stopTest();

        System.assertEquals(5, results.size(), 'Expected all five seeded checklist items');

        Integer groupOneCount = 0;
        Integer groupTwoCount = 0;
        for (OpportunityDocumentPortalController.DocumentChecklistResponse r : results) {
            if (r.groupNumber == 1) {
                groupOneCount++;
            } else if (r.groupNumber == 2) {
                groupTwoCount++;
            }
        }
        System.assertEquals(4, groupOneCount, 'Expected four checklist items to default to group 1');
        System.assertEquals(1, groupTwoCount, 'Expected exactly one checklist item to resolve to group 2');
    }

    // ---------- initializePortal ----------

    @isTest
    static void testInitializePortal_TokenNotFoundThrowsQueryException() {
        Boolean threw = false;
        Test.startTest();
        try {
            OpportunityDocumentPortalController.initializePortal('TOKEN_DOES_NOT_EXIST');
        } catch (QueryException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Expected a QueryException when no Portal_Access__c matches the token');
    }

    @isTest
    static void testInitializePortal_NotActiveStatusThrows() {
        Boolean threw = false;
        Test.startTest();
        try {
            OpportunityDocumentPortalController.initializePortal('TOKEN_CANCELLED');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Expected an AuraHandledException for a non-Active portal link');
    }

    @isTest
    static void testInitializePortal_ExpiredThrows() {
        Boolean threw = false;
        Test.startTest();
        try {
            OpportunityDocumentPortalController.initializePortal('TOKEN_EXPIRED');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Expected an AuraHandledException for an expired portal link');
    }

    @isTest
    static void testInitializePortal_AccountMismatchThrows() {
        Boolean threw = false;
        Test.startTest();
        try {
            OpportunityDocumentPortalController.initializePortal('TOKEN_MISMATCH');
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        System.assert(threw, 'Expected an AuraHandledException when Contact and Opportunity belong to different Accounts');
    }

    @isTest
    static void testInitializePortal_SuccessReturnsPopulatedResponse() {
        Test.startTest();
        OpportunityDocumentPortalController.PortalInitializationResponse response =
            OpportunityDocumentPortalController.initializePortal('TOKEN_ACTIVE');
        Test.stopTest();

        System.assertEquals(true, response.success);
        System.assertNotEquals(null, response.contactId);
        System.assertEquals('Jane Applicant', response.contactName);
        System.assertEquals('jane.applicant@example.com', response.contactEmail);
        System.assertNotEquals(null, response.opportunityId);
        System.assertEquals('Primary Test Opportunity', response.opportunityName);
        System.assertEquals('Documents Requested', response.opportunityStage);
    }

    // ---------- getChecklistFiles ----------

    @isTest
    static void testGetChecklistFiles_NullListReturnsEmpty() {
        Test.startTest();
        List<OpportunityDocumentPortalController.DocumentFileResponse> results =
            OpportunityDocumentPortalController.getChecklistFiles(null);
        Test.stopTest();
        System.assertEquals(0, results.size(), 'Expected an empty list when applicantChecklistIds is null');
    }

    @isTest
    static void testGetChecklistFiles_EmptyListReturnsEmpty() {
        Test.startTest();
        List<OpportunityDocumentPortalController.DocumentFileResponse> results =
            OpportunityDocumentPortalController.getChecklistFiles(new List<Id>());
        Test.stopTest();
        System.assertEquals(0, results.size(), 'Expected an empty list when applicantChecklistIds is empty');
    }

    @isTest
    static void testGetChecklistFiles_SuccessReturnsLinkedFiles() {
        Applicant_Checklist__c ac = [SELECT Id FROM Applicant_Checklist__c LIMIT 1];

        ContentVersion cv = new ContentVersion(
            Title = 'ApplicantFile',
            PathOnClient = 'ApplicantFile.pdf',
            VersionData = Blob.valueOf('applicant uploaded content'),
            FirstPublishLocationId = ac.Id
        );
        insert cv;

        Test.startTest();
        List<OpportunityDocumentPortalController.DocumentFileResponse> results =
            OpportunityDocumentPortalController.getChecklistFiles(new List<Id>{ ac.Id });
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Expected one linked file for the checklist item');
        OpportunityDocumentPortalController.DocumentFileResponse file = results[0];
        System.assertEquals(ac.Id, file.applicantChecklistId);
        System.assertEquals('ApplicantFile.pdf', file.fileName);
        System.assertNotEquals(null, file.contentDocumentId);
        System.assertNotEquals(null, file.contentVersionId);
        System.assertNotEquals(null, file.uploadedDate);
    }
}