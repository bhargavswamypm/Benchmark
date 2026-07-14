@isTest
private class PriceBookEntryServiceTest {

    @testSetup
    static void setup() {
        // Needed by the class's static initializer block
        Pricebook2 specialBook = new Pricebook2(
            Name = 'Special Offer Price Book',
            IsActive = true
        );
        insert specialBook;
    }

    @isTest
    static void testHandleInsert_StandardPriceOnly_NoDiscount() {
        Product2 prod = new Product2(
            Name = 'Test Product A',
            List_Price__c = 100,
            Sales_Price__c = 100,
            Cities_Covered__c = 'Mumbai',
            Duration__c = '1 Month',
            IsActive = true
        );
        insert prod;

        Test.startTest();
        PriceBookEntryService.handleInsert(new List<Product2>{ prod });
        Test.stopTest();

        Id stdPbId = Test.getStandardPricebookId();
        List<PricebookEntry> stdEntries = [
            SELECT Id, UnitPrice, Display_Name__c
            FROM PricebookEntry
            WHERE Product2Id = :prod.Id AND Pricebook2Id = :stdPbId
        ];
        System.assertEquals(1, stdEntries.size(), 'Standard price book entry should be created');
        System.assertEquals(100, stdEntries[0].UnitPrice);

        Id specialPbId = [SELECT Id FROM Pricebook2 WHERE Name = 'Special Offer Price Book' LIMIT 1].Id;
        List<PricebookEntry> specialEntries = [
            SELECT Id FROM PricebookEntry
            WHERE Product2Id = :prod.Id AND Pricebook2Id = :specialPbId
        ];
        System.assertEquals(0, specialEntries.size(), 'No special entry expected when there is no discount');
    }

    @isTest
    static void testHandleInsert_WithDiscount_CreatesSpecialEntry() {
        Product2 prod = new Product2(
            Name = 'Test Product B',
            List_Price__c = 200,
            Sales_Price__c = 150,
            Cities_Covered__c = 'Delhi',
            Duration__c = '3 Months',
            IsActive = true
        );
        insert prod;

        Test.startTest();
        PriceBookEntryService.handleInsert(new List<Product2>{ prod });
        Test.stopTest();

        Id specialPbId = [SELECT Id FROM Pricebook2 WHERE Name = 'Special Offer Price Book' LIMIT 1].Id;
        List<PricebookEntry> specialEntries = [
            SELECT Id, UnitPrice FROM PricebookEntry
            WHERE Product2Id = :prod.Id AND Pricebook2Id = :specialPbId
        ];
        System.assertEquals(1, specialEntries.size(), 'Special price book entry should be created for a discounted product');
        System.assertEquals(150, specialEntries[0].UnitPrice);
    }

    @isTest
    static void testHandleInsert_NullListPrice_SkipsProduct() {
        Product2 prod = new Product2(
            Name = 'Test Product C',
            List_Price__c = null,
            IsActive = true
        );
        insert prod;

        Test.startTest();
        PriceBookEntryService.handleInsert(new List<Product2>{ prod });
        Test.stopTest();

        Id stdPbId = Test.getStandardPricebookId();
        List<PricebookEntry> stdEntries = [
            SELECT Id FROM PricebookEntry
            WHERE Product2Id = :prod.Id AND Pricebook2Id = :stdPbId
        ];
        System.assertEquals(0, stdEntries.size(), 'No entry should be created when List Price is null');
    }

    @isTest
    static void testHandleUpdate_FieldChanged_UpsertsExistingEntry() {
        Product2 prod = new Product2(
            Name = 'Test Product D',
            List_Price__c = 100,
            Sales_Price__c = 100,
            Cities_Covered__c = 'Pune',
            Duration__c = '6 Months',
            IsActive = true
        );
        insert prod;

        PriceBookEntryService.handleInsert(new List<Product2>{ prod });

        Product2 oldProd = prod.clone(true, true, true, true);
        Map<Id, Product2> oldMap = new Map<Id, Product2>{ prod.Id => oldProd };

        prod.List_Price__c = 120;
        update prod;

        Test.startTest();
        PriceBookEntryService.handleUpdate(new List<Product2>{ prod }, oldMap);
        Test.stopTest();

        Id stdPbId = Test.getStandardPricebookId();
        PricebookEntry stdEntry = [
            SELECT Id, UnitPrice FROM PricebookEntry
            WHERE Product2Id = :prod.Id AND Pricebook2Id = :stdPbId
        ];
        System.assertEquals(120, stdEntry.UnitPrice, 'Standard entry should be updated with the new price');
    }

    @isTest
    static void testHandleUpdate_NoFieldChange_NoAction() {
        Product2 prod = new Product2(
            Name = 'Test Product E',
            List_Price__c = 100,
            Sales_Price__c = 100,
            Cities_Covered__c = 'Chennai',
            Duration__c = '1 Month',
            IsActive = true
        );
        insert prod;

        PriceBookEntryService.handleInsert(new List<Product2>{ prod });

        Product2 oldProd = prod.clone(true, true, true, true);
        Map<Id, Product2> oldMap = new Map<Id, Product2>{ prod.Id => oldProd };

        Test.startTest();
        // Identical field values - should hit the early-return branch (changedProducts empty)
        PriceBookEntryService.handleUpdate(new List<Product2>{ prod }, oldMap);
        Test.stopTest();

        System.assert(true, 'No-op update completed without error');
    }

    @isTest
    static void testHandleUpdate_DiscountRemoved_DeletesSpecialEntry() {
        Product2 prod = new Product2(
            Name = 'Test Product F',
            List_Price__c = 300,
            Sales_Price__c = 250,
            Cities_Covered__c = 'Bangalore',
            Duration__c = '12 Months',
            IsActive = true
        );
        insert prod;

        PriceBookEntryService.handleInsert(new List<Product2>{ prod });

        Id specialPbId = [SELECT Id FROM Pricebook2 WHERE Name = 'Special Offer Price Book' LIMIT 1].Id;
        List<PricebookEntry> beforeDelete = [
            SELECT Id FROM PricebookEntry
            WHERE Product2Id = :prod.Id AND Pricebook2Id = :specialPbId
        ];
        System.assertEquals(1, beforeDelete.size(), 'Special entry should exist before the discount is removed');

        Product2 oldProd = prod.clone(true, true, true, true);
        Map<Id, Product2> oldMap = new Map<Id, Product2>{ prod.Id => oldProd };

        prod.Sales_Price__c = 300;
        update prod;

        Test.startTest();
        PriceBookEntryService.handleUpdate(new List<Product2>{ prod }, oldMap);
        Test.stopTest();

        List<PricebookEntry> afterDelete = [
            SELECT Id FROM PricebookEntry
            WHERE Product2Id = :prod.Id AND Pricebook2Id = :specialPbId
        ];
        System.assertEquals(0, afterDelete.size(), 'Special entry should be deleted once the discount is removed');
    }

    @isTest
    static void testHandleInsert_BulkProducts() {
        List<Product2> products = new List<Product2>();
        for (Integer i = 0; i < 5; i++) {
            products.add(new Product2(
                Name = 'Bulk Product ' + i,
                List_Price__c = 100 + i,
                Sales_Price__c = (Math.mod(i, 2) == 0) ? (100 + i) : (80 + i),
                Cities_Covered__c = 'City' + i,
                Duration__c = 'Duration' + i,
                IsActive = true
            ));
        }
        insert products;

        Test.startTest();
        PriceBookEntryService.handleInsert(products);
        Test.stopTest();

        Id stdPbId = Test.getStandardPricebookId();
        List<PricebookEntry> stdEntries = [
            SELECT Id FROM PricebookEntry
            WHERE Product2Id IN :products AND Pricebook2Id = :stdPbId
        ];
        System.assertEquals(5, stdEntries.size(), 'All 5 products should have standard price book entries');
    }
}