@IsTest
private class ApplicantChecklistGeneratorTest {


@IsTest
static void testGenerateApplicantChecklist() {

    // Account
    Account acc = new Account(
        Name = 'Test Account'
    );
    insert acc;

    // Contact
    Contact con = new Contact(
        LastName = 'Test Contact',
        AccountId = acc.Id
    );
    insert con;

    // Opportunity
    Opportunity opp = new Opportunity(
        Name = 'Test Opportunity',
        StageName = 'Prospecting',
        CloseDate = Date.today().addDays(30),
        AccountId = acc.Id
    );
    insert opp;

    // Product
    Product2 prod = new Product2(
        Name = 'US Tour',
        IsActive = true
    );
    insert prod;

    // Standard Pricebook
    Id stdPbId = Test.getStandardPricebookId();

    PricebookEntry pbe = new PricebookEntry(
        Pricebook2Id = stdPbId,
        Product2Id = prod.Id,
        UnitPrice = 100,
        IsActive = true
    );
    insert pbe;

    // Opportunity Product
    OpportunityLineItem oli = new OpportunityLineItem(
        OpportunityId = opp.Id,
        PricebookEntryId = pbe.Id,
        Quantity = 1,
        UnitPrice = 100
    );
    insert oli;

    // Document Master
    Document_Master__c doc = new Document_Master__c(
        Name = 'Passport'
    );
    insert doc;

    // Checklist Master
    Checklist_Master__c checklist = new Checklist_Master__c(
        Name = 'Passport Checklist',
        Product__c = prod.Id,
        Document_Master__c = doc.Id
    );
    insert checklist;

    ApplicantChecklistGenerator.Request req =
        new ApplicantChecklistGenerator.Request();

    req.opportunityId = opp.Id;
    req.contactIds = new List<Id>{ con.Id };

    Test.startTest();

    ApplicantChecklistGenerator.generate(
        new List<ApplicantChecklistGenerator.Request>{ req }
    );

    Test.stopTest();

    List<Applicant_Checklist__c> results = [
        SELECT Id,
               Opportunity__c,
               Contact__c,
               Document_Master__c,
               Status__c
        FROM Applicant_Checklist__c
    ];

    System.assertEquals(
        1,
        results.size()
    );

    System.assertEquals(
        opp.Id,
        results[0].Opportunity__c
    );

    System.assertEquals(
        con.Id,
        results[0].Contact__c
    );

    System.assertEquals(
        doc.Id,
        results[0].Document_Master__c
    );

    System.assertEquals(
        'Pending',
        results[0].Status__c
    );
}

@IsTest
static void testGenerate_NoRequests() {

    Test.startTest();

    ApplicantChecklistGenerator.generate(
        new List<ApplicantChecklistGenerator.Request>()
    );

    Test.stopTest();

    System.assert(true);
}


}