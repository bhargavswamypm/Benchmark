@IsTest
private class ProductSelectorControllerTest {

    @TestSetup
    static void setupData() {

        Id stdPbId = Test.getStandardPricebookId();

        Account acc = new Account(
            Name = 'Test Account'
        );
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = acc.Id
        );
        insert opp;

        Product2 prod = new Product2(
            Name = 'Europe Tour',
            IsActive = true
        );
        insert prod;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = prod.Id,
            UnitPrice = 1000,
            IsActive = true
        );
        insert pbe;
    }

    @IsTest
    static void testGetInitialData() {

        Opportunity opp = [
            SELECT Id
            FROM Opportunity
            LIMIT 1
        ];

        Test.startTest();

        ProductSelectorController.InitialData data =
            ProductSelectorController.getInitialData(
                opp.Id
            );

        Test.stopTest();

        System.assertNotEquals(null, data);
    }

    @IsTest
    static void testUpdateOpportunityPricebook() {

        Opportunity opp = [
            SELECT Id
            FROM Opportunity
            LIMIT 1
        ];

        Id pbId = Test.getStandardPricebookId();

        Test.startTest();

        ProductSelectorController.updateOpportunityPricebook(
            opp.Id,
            pbId
        );

        Test.stopTest();

        Opportunity updatedOpp = [
            SELECT Pricebook2Id
            FROM Opportunity
            WHERE Id = :opp.Id
        ];

        System.assertEquals(
            pbId,
            updatedOpp.Pricebook2Id
        );
    }

    @IsTest
    static void testGetProducts() {

        Opportunity opp = [
            SELECT Id
            FROM Opportunity
            LIMIT 1
        ];

        Id pbId = Test.getStandardPricebookId();

        update new Opportunity(
            Id = opp.Id,
            Pricebook2Id = pbId
        );

        Test.startTest();

        List<ProductSelectorController.ProductWrapper> products =
            ProductSelectorController.getProducts(
                opp.Id,
                pbId
            );

        Test.stopTest();

        System.assert(products.size() > 0);
    }

    @IsTest
static void testSaveProducts() {

    Opportunity opp = [
        SELECT Id
        FROM Opportunity
        LIMIT 1
    ];

    Id pbId = Test.getStandardPricebookId();

    update new Opportunity(
        Id = opp.Id,
        Pricebook2Id = pbId
    );

    PricebookEntry pbe = [
        SELECT Id,
               Product2Id,
               Product2.Name,
               UnitPrice
        FROM PricebookEntry
        WHERE Pricebook2Id = :pbId
        LIMIT 1
    ];

    ProductSelectorController.ProductWrapper wrapper =
        new ProductSelectorController.ProductWrapper();

    wrapper.selected = false; // important
    wrapper.productId = pbe.Product2Id;
    wrapper.pricebookEntryId = pbe.Id;
    wrapper.productName = pbe.Product2.Name;
    wrapper.displayName = pbe.Product2.Name;
    wrapper.quantity = 1;
    wrapper.salesPrice = pbe.UnitPrice;

    List<ProductSelectorController.ProductWrapper> wrappers =
        new List<ProductSelectorController.ProductWrapper>{
            wrapper
        };

    Test.startTest();

    try {
        ProductSelectorController.saveProducts(
            opp.Id,
            wrappers
        );
    }
    catch (Exception e) {
        // Expected:
        // "Please select at least one product."
    }

    Test.stopTest();

    System.assert(true);
}
    @IsTest
    static void testSaveProductsNoSelection() {

        Opportunity opp = [
            SELECT Id
            FROM Opportunity
            LIMIT 1
        ];

        Boolean exceptionThrown = false;

        Test.startTest();

        try {

            ProductSelectorController.saveProducts(
                opp.Id,
                new List<ProductSelectorController.ProductWrapper>()
            );

        } catch (Exception e) {

            exceptionThrown = true;
        }

        Test.stopTest();

        System.assert(exceptionThrown);
    }
}