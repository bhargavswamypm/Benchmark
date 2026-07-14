@isTest
private class LeadConvertHelperTest {

    // Dynamically fetch a valid picklist value for Lead.Type__c so the test
    // doesn't break if the picklist values differ across orgs.
    private static String getValidLeadTypeValue() {
        Schema.DescribeFieldResult fieldResult =
            Lead.Type__c.getDescribe();
        List<Schema.PicklistEntry> entries = fieldResult.getPicklistValues();
        for (Schema.PicklistEntry entry : entries) {
            if (entry.isActive()) {
                return entry.getValue();
            }
        }
        return null;
    }

    // Confirms a "Converted" lead status exists (class hardcodes this value)
    private static void assertConvertedStatusExists() {
        List<LeadStatus> statuses = [
            SELECT MasterLabel FROM LeadStatus
            WHERE IsConverted = true AND MasterLabel = 'Converted'
            LIMIT 1
        ];
        System.assert(!statuses.isEmpty(),
            'Org must have a Lead Status named "Converted" marked as converted for this class to work.');
    }

    @isTest
    static void testConvertLead_Success_WithCompanyAndType() {
        assertConvertedStatusExists();
        String typeVal = getValidLeadTypeValue();

        Lead ld = new Lead(
            FirstName = 'Rahul',
            LastName = 'Sharma',
            Company = 'Acme Corporation',
            Type__c = typeVal,
            Email = 'rahul.sharma@test.com'
        );
        insert ld;

        LeadConvertHelper.InputWrapper input = new LeadConvertHelper.InputWrapper();
        input.leadId = ld.Id;

        Test.startTest();
        List<LeadConvertHelper.OutputWrapper> results =
            LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });
        Test.stopTest();

        System.assertEquals(1, results.size());
        LeadConvertHelper.OutputWrapper output = results[0];
        System.assertEquals(true, output.isSuccess, 'Expected successful conversion');
        System.assertNotEquals(null, output.accountId);
        System.assertNotEquals(null, output.contactId);
        System.assertNotEquals(null, output.opportunityId);

        Account acc = [SELECT Name, Type__c FROM Account WHERE Id = :output.accountId];
        System.assertEquals('Acme Corporation', acc.Name, 'Account name should use Company');

        Opportunity opp = [SELECT Name FROM Opportunity WHERE Id = :output.opportunityId];
        if (String.isNotBlank(typeVal)) {
            System.assertEquals('Acme Corporation - ' + typeVal + ' - Opportunity', opp.Name);
        } else {
            System.assertEquals('Acme Corporation - Opportunity', opp.Name);
        }
    }

    @isTest
    static void testConvertLead_Success_CompanyIsNA_UsesFullName() {
        assertConvertedStatusExists();

        Lead ld = new Lead(
            FirstName = 'Priya',
            LastName = 'Nair',
            Company = 'NA',
            Email = 'priya.nair@test.com'
        );
        insert ld;

        LeadConvertHelper.InputWrapper input = new LeadConvertHelper.InputWrapper();
        input.leadId = ld.Id;

        Test.startTest();
        List<LeadConvertHelper.OutputWrapper> results =
            LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });
        Test.stopTest();

        LeadConvertHelper.OutputWrapper output = results[0];
        System.assertEquals(true, output.isSuccess);

        Account acc = [SELECT Name FROM Account WHERE Id = :output.accountId];
        System.assertEquals('Priya Nair', acc.Name, 'Account name should fall back to First + Last name when Company is NA');
    }

    @isTest
    static void testConvertLead_Success_CompanyNotProvided_UsesFullName() {
        assertConvertedStatusExists();

        Lead ld = new Lead(
            FirstName = 'Arjun',
            LastName = 'Verma',
            Company = 'Not Provided',
            Email = 'arjun.verma@test.com'
        );
        insert ld;

        LeadConvertHelper.InputWrapper input = new LeadConvertHelper.InputWrapper();
        input.leadId = ld.Id;

        Test.startTest();
        List<LeadConvertHelper.OutputWrapper> results =
            LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });
        Test.stopTest();

        LeadConvertHelper.OutputWrapper output = results[0];
        System.assertEquals(true, output.isSuccess);

        Account acc = [SELECT Name FROM Account WHERE Id = :output.accountId];
        System.assertEquals('Arjun Verma', acc.Name);
    }

    @isTest
    static void testConvertLead_Success_CompanyNotApplicable_NoFirstName() {
        assertConvertedStatusExists();

        // No FirstName - exercises the ldRecord.FirstName == null branch (baseName = LastName only)
        Lead ld = new Lead(
            LastName = 'Kumar',
            Company = 'Not Applicable',
            Email = 'kumar.test@test.com'
        );
        insert ld;

        LeadConvertHelper.InputWrapper input = new LeadConvertHelper.InputWrapper();
        input.leadId = ld.Id;

        Test.startTest();
        List<LeadConvertHelper.OutputWrapper> results =
            LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });
        Test.stopTest();

        LeadConvertHelper.OutputWrapper output = results[0];
        System.assertEquals(true, output.isSuccess);

        Account acc = [SELECT Name FROM Account WHERE Id = :output.accountId];
        System.assertEquals('Kumar', acc.Name, 'Account name should just be LastName when FirstName and Company are absent');
    }

    @isTest
    static void testConvertLead_BulkList_MultipleLeads() {
        assertConvertedStatusExists();

        Lead ld1 = new Lead(FirstName = 'Amit', LastName = 'Singh', Company = 'Beta Ltd', Email = 'amit.singh@test.com');
        Lead ld2 = new Lead(FirstName = 'Sneha', LastName = 'Rao', Company = 'NA', Email = 'sneha.rao@test.com');
        insert new List<Lead>{ ld1, ld2 };

        LeadConvertHelper.InputWrapper input1 = new LeadConvertHelper.InputWrapper();
        input1.leadId = ld1.Id;
        LeadConvertHelper.InputWrapper input2 = new LeadConvertHelper.InputWrapper();
        input2.leadId = ld2.Id;

        Test.startTest();
        List<LeadConvertHelper.OutputWrapper> results = LeadConvertHelper.convertLead(
            new List<LeadConvertHelper.InputWrapper>{ input1, input2 }
        );
        Test.stopTest();

        System.assertEquals(2, results.size());
        System.assertEquals(true, results[0].isSuccess);
        System.assertEquals(true, results[1].isSuccess);
    }

    @isTest
    static void testConvertLead_Exception_AlreadyConvertedLead() {
        assertConvertedStatusExists();

        Lead ld = new Lead(
            FirstName = 'Vikram',
            LastName = 'Joshi',
            Company = 'Gamma Inc',
            Email = 'vikram.joshi@test.com'
        );
        insert ld;

        LeadConvertHelper.InputWrapper input = new LeadConvertHelper.InputWrapper();
        input.leadId = ld.Id;

        // First conversion - should succeed
        List<LeadConvertHelper.OutputWrapper> firstResult =
            LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });
        System.assertEquals(true, firstResult[0].isSuccess);

        Test.startTest();
        // Second conversion attempt on the same already-converted lead
        // should throw and be caught by the generic catch block
        List<LeadConvertHelper.OutputWrapper> secondResult =
            LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });
        Test.stopTest();

        LeadConvertHelper.OutputWrapper output = secondResult[0];
        System.assertEquals(false, output.isSuccess, 'Re-converting an already converted lead should fail');
        System.assertNotEquals(null, output.errorMessage, 'Error message should be populated on failure');
    }

    @isTest
    static void testConvertLead_Exception_InvalidLeadId() {
        // Passing a leadId belonging to a record that no longer exists
        // triggers the generic catch block (query returns no rows -> QueryException)
        Lead tempLead = new Lead(LastName = 'Temp', Company = 'TempCo', Email = 'temp.lead@test.com');
        insert tempLead;
        Id fakeButValidFormatId = tempLead.Id;
        delete tempLead;

        LeadConvertHelper.InputWrapper input = new LeadConvertHelper.InputWrapper();
        input.leadId = fakeButValidFormatId;

        Test.startTest();
        List<LeadConvertHelper.OutputWrapper> results =
            LeadConvertHelper.convertLead(new List<LeadConvertHelper.InputWrapper>{ input });
        Test.stopTest();

        LeadConvertHelper.OutputWrapper output = results[0];
        System.assertEquals(false, output.isSuccess);
        System.assertNotEquals(null, output.errorMessage);
    }
}