/**
 * Author      : Bhargav
 * Description : Service class for synchronizing Product records with
 * Standard and Special Price Books. Maintains Price Book Entries and
 * updates pricing information whenever product details change.
 */
public without sharing class PriceBookEntryService {

    private static Id standardPriceBookId;
    private static Id specialPriceBookId;

    static{
        initializePricebooks();
    }

    private static void initializePricebooks(){

        standardPriceBookId =
            Test.isRunningTest()
            ? Test.getStandardPricebookId()
            : [
                SELECT Id
                FROM Pricebook2
                WHERE IsStandard = true
                LIMIT 1
            ].Id;

        List<Pricebook2> books = [

            SELECT Id

            FROM Pricebook2

            WHERE Name = 'Special Offer Price Book'

            LIMIT 1

        ];

        if(!books.isEmpty()){

            specialPriceBookId = books[0].Id;

        }

    }

    public static void handleInsert(
        List<Product2> products
    ){

        processProducts(
            products,
            null,
            true
        );

    }

    public static void handleUpdate(

        List<Product2> newProducts,

        Map<Id,Product2> oldMap

    ){

        processProducts(

            newProducts,

            oldMap,

            false

        );

    }

    private static void processProducts(

        List<Product2> products,

        Map<Id,Product2> oldMap,

        Boolean isInsert

    ){

        Set<Id> changedProducts = new Set<Id>();

        for(Product2 p : products){

            if(

                isInsert ||

                p.Name != oldMap.get(p.Id).Name ||

                p.List_Price__c != oldMap.get(p.Id).List_Price__c ||

                p.Sales_Price__c != oldMap.get(p.Id).Sales_Price__c ||

                p.Cities_Covered__c != oldMap.get(p.Id).Cities_Covered__c ||

                p.Duration__c != oldMap.get(p.Id).Duration__c

            ){

                changedProducts.add(p.Id);

            }

        }

        if(changedProducts.isEmpty()){

            return;

        }

        Map<String,PricebookEntry> existingEntries =
            new Map<String,PricebookEntry>();

        for(PricebookEntry pbe : [

            SELECT

                Id,

                Product2Id,

                Pricebook2Id,

                UnitPrice,

                Display_Name__c,

                Cities_Covered_txt__c,

                Duration__c,

                Quantity__c,

                Sales_Price__c

            FROM PricebookEntry

            WHERE Product2Id IN :changedProducts

        ]){

            existingEntries.put(

                pbe.Product2Id + '-' + pbe.Pricebook2Id,

                pbe

            );

        }

        List<PricebookEntry> upserts =
            new List<PricebookEntry>();

        List<PricebookEntry> deletes =
            new List<PricebookEntry>();

for(Product2 p : products){

            if(!changedProducts.contains(p.Id)){
                continue;
            }

            if(p.List_Price__c == null){
                continue;
            }

            //==========================================================
            // STANDARD PRICE BOOK
            //==========================================================

            String standardKey = p.Id + '-' + standardPriceBookId;

            if(existingEntries.containsKey(standardKey)){

                PricebookEntry stdEntry = existingEntries.get(standardKey);

                populatePricebookEntry(
                    stdEntry,
                    p,
                    p.List_Price__c
                );

                upserts.add(stdEntry);

            }else{

                PricebookEntry stdEntry = new PricebookEntry(
                    Product2Id = p.Id,
                    Pricebook2Id = standardPriceBookId,
                    IsActive = true
                );

                populatePricebookEntry(
                    stdEntry,
                    p,
                    p.List_Price__c
                );

                upserts.add(stdEntry);

            }

            //==========================================================
            // SPECIAL PRICE BOOK
            //==========================================================

            Boolean hasDiscount =
                p.Sales_Price__c != null &&
                p.Sales_Price__c != p.List_Price__c;

            if(specialPriceBookId != null){

                String specialKey = p.Id + '-' + specialPriceBookId;

                if(hasDiscount){

                    if(existingEntries.containsKey(specialKey)){

                        PricebookEntry specialEntry =
                            existingEntries.get(specialKey);

                        populatePricebookEntry(
                            specialEntry,
                            p,
                            p.Sales_Price__c
                        );

                        upserts.add(specialEntry);

                    }else{

                        PricebookEntry specialEntry =
                            new PricebookEntry(
                                Product2Id = p.Id,
                                Pricebook2Id = specialPriceBookId,
                                IsActive = true
                            );

                        populatePricebookEntry(
                            specialEntry,
                            p,
                            p.Sales_Price__c
                        );

                        upserts.add(specialEntry);

                    }

                }else{

                    if(existingEntries.containsKey(specialKey)){

                        deletes.add(
                            existingEntries.get(specialKey)
                        );

                    }

                }

            }

        }

        if(!upserts.isEmpty()){

            upsert upserts;

        }

        if(!deletes.isEmpty()){

            delete deletes;

        }

    }

    //==============================================================
    // COMMON FIELD MAPPING
    //==============================================================

    private static void populatePricebookEntry(

        PricebookEntry pbe,

        Product2 product,

        Decimal unitPrice

    ){

        pbe.UnitPrice = unitPrice;

        pbe.Display_Name__c = product.Name;

        pbe.Cities_Covered_txt__c =
            product.Cities_Covered__c;

        pbe.Duration_txt__c =
            product.Duration__c;

        pbe.Quantity__c = 1;

        // Store Product List Price
        pbe.Sales_Price__c =
            product.List_Price__c;

    }

}