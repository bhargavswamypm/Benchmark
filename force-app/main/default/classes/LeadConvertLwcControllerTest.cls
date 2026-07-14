@isTest
private class LeadConvertLwcControllerTest {

    private static void assertConvertedStatusExists() {
        List<LeadStatus> statuses = [
            SELECT MasterLabel FROM LeadStatus
            WHERE IsConverted = true AND MasterLabel = 'Converted'
            LIMIT 1
        ];
        System.assert(!statuses.isEmpty(),
            'Org must have a Lead Status named "Converted" marked as converted.');
    }

    @isTest
    static void testRunConversion_Success() {
        assertConvertedStatusExists();

        Lead ld = new Lead(
            FirstName = 'Neha',
            LastName = 'Patel',
            Company = 'Delta Solutions',
            Email = 'neha.patel@test.com'
        );
        insert ld;

        Test.startTest();
        LeadConvertLwcController.ConvertResult result =
            LeadConvertLwcController.runConversion(ld.Id);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result wrapper should not be null');
        System.assertNotEquals(null, result.opportunityId,
            'Expected an Opportunity Id to be returned on successful conversion');

        Opportunity opp = [SELECT Id, Name FROM Opportunity WHERE Id = :result.opportunityId];
        System.assertNotEquals(null, opp, 'Opportunity should exist after conversion');

        Lead convertedLead = [SELECT IsConverted FROM Lead WHERE Id = :ld.Id];
        System.assertEquals(true, convertedLead.IsConverted, 'Lead should be marked converted');
    }

    @isTest
    static void testRunConversion_Success_CompanyIsNA() {
        assertConvertedStatusExists();

        Lead ld = new Lead(
            FirstName = 'Rohit',
            LastName = 'Mehta',
            Company = 'NA',
            Email = 'rohit.mehta@test.com'
        );
        insert ld;

        Test.startTest();
        LeadConvertLwcController.ConvertResult result =
            LeadConvertLwcController.runConversion(ld.Id);
        Test.stopTest();

        System.assertNotEquals(null, result.opportunityId,
            'Expected successful conversion even when Company is NA');
    }

    @isTest
    static void testRunConversion_Failure_LeadDoesNotExist() {
        // Insert then delete a lead so we have a validly formatted Id
        // that no longer resolves to a record - forces the flow down its
        // fault/default path, populating errorMessage instead of opportunityId.
        Lead tempLead = new Lead(
            LastName = 'Temp',
            Company = 'TempCo',
            Email = 'temp.lead@test.com'
        );
        insert tempLead;
        Id nonExistentLeadId = tempLead.Id;
        delete tempLead;

        Test.startTest();
        LeadConvertLwcController.ConvertResult result =
            LeadConvertLwcController.runConversion(nonExistentLeadId);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result wrapper should still be returned, not null');
        System.assertEquals(null, result.opportunityId,
            'No Opportunity should be created for a non-existent lead');
    }

    @isTest
    static void testRunConversion_Failure_AlreadyConvertedLead() {
        assertConvertedStatusExists();

        Lead ld = new Lead(
            FirstName = 'Karan',
            LastName = 'Malhotra',
            Company = 'Epsilon Corp',
            Email = 'karan.malhotra@test.com'
        );
        insert ld;

        // Convert once directly so the lead is already converted
        LeadConvertHelper.InputWrapper input = new LeadConvertHelper.InputWrapper();
        input.leadId = ld.Id;
        LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });

        Test.startTest();
        // Second attempt through the controller/flow on the same lead should fail gracefully
        LeadConvertLwcController.ConvertResult result =
            LeadConvertLwcController.runConversion(ld.Id);
        Test.stopTest();

        System.assertNotEquals(null, result);
        System.assertEquals(null, result.opportunityId,
            'Re-converting an already converted lead should not return a new Opportunity Id');
    }
}