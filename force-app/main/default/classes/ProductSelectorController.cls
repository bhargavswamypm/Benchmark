/**
 * Author      : Bhargav
 * Description : Backend controller for Opportunity Product selection.
 * Manages Price Book selection, retrieves available products,
 * validates product entries, and adds selected products to Opportunities.
 */
public with sharing class ProductSelectorController {

    //==========================================================================
    // Wrapper Classes
    //==========================================================================

    public class InitialData {

        @AuraEnabled
        public Boolean hasPricebook;

        @AuraEnabled
        public Id pricebookId;

        @AuraEnabled
        public List<PricebookOption> pricebooks;

    }

    public class PricebookOption {

        @AuraEnabled
        public Id value;

        @AuraEnabled
        public String label;

    }

    public class ProductWrapper {

        @AuraEnabled
        public Boolean selected = false;

        @AuraEnabled
        public Boolean alreadyAdded = false;

        @AuraEnabled
        public Id productId;

        @AuraEnabled
        public Id pricebookEntryId;

        @AuraEnabled
        public String productName;

        @AuraEnabled
        public String displayName;

        @AuraEnabled
        public Decimal salesPrice;

        @AuraEnabled
        public Integer quantity = 1;

        @AuraEnabled
        public String citiesCovered;

        @AuraEnabled
        public String duration;

        @AuraEnabled
        public Date departureDate;

        @AuraEnabled
        public String description;

    }

    public class SaveResponse {

        @AuraEnabled
        public Integer inserted;

    }

    //==========================================================================
    // Initial Data
    //==========================================================================

    @AuraEnabled(cacheable=true)
    public static InitialData getInitialData(Id opportunityId) {

List<Opportunity> oppList = [
    SELECT Id, Name, Pricebook2Id
    FROM Opportunity
    WHERE Id = :opportunityId
    LIMIT 1
];

if (oppList.isEmpty()) {
    throw new AuraHandledException('Opportunity not found.');
}

Opportunity opp = oppList[0];

        InitialData response = new InitialData();

        response.hasPricebook = opp.Pricebook2Id != null;
        response.pricebookId = opp.Pricebook2Id;
        response.pricebooks = new List<PricebookOption>();

        if (!response.hasPricebook) {

            for (Pricebook2 pb : [

                SELECT
                    Id,
                    Name

                FROM Pricebook2

                WHERE IsActive = true

                ORDER BY Name

            ]) {

                PricebookOption option = new PricebookOption();

                option.value = pb.Id;
                option.label = pb.Name;

                response.pricebooks.add(option);

            }

        }

        return response;

    }

    //==========================================================================
    // Update Opportunity Pricebook
    //==========================================================================

    @AuraEnabled
    public static void updateOpportunityPricebook(

        Id opportunityId,

        Id pricebookId

    ) {

        if (!Schema.sObjectType.Opportunity.isUpdateable()) {

            throw new AuraHandledException(
                'You do not have permission to update Opportunity.'
            );

        }

        Integer existingProducts = [

            SELECT COUNT()

            FROM OpportunityLineItem

            WHERE OpportunityId = :opportunityId

        ];

        if (existingProducts > 0) {

            throw new AuraHandledException(
                'Products already exist on this Opportunity. Remove them before changing the Price Book.'
            );

        }

        update new Opportunity(
            Id = opportunityId,
            Pricebook2Id = pricebookId
        );

    }

    //==========================================================================
    // Get Products
    //==========================================================================

    @AuraEnabled(cacheable=true)
    public static List<ProductWrapper> getProducts(

        Id opportunityId,

        Id pricebookId

    ) {

        Set<Id> existingEntries = new Set<Id>();

        for (OpportunityLineItem oli : [

            SELECT PricebookEntryId

            FROM OpportunityLineItem

            WHERE OpportunityId = :opportunityId

        ]) {

            existingEntries.add(oli.PricebookEntryId);

        }

        List<ProductWrapper> results = new List<ProductWrapper>();

        for (PricebookEntry pbe : [

            SELECT
                Id,
                Product2Id,
                Product2.Name,
                UnitPrice,
                Cities_Covered__c,
                Duration__c,
                Departure_Date__c
                        FROM PricebookEntry

            WHERE
                Pricebook2Id = :pricebookId
                AND IsActive = true
                AND Product2.IsActive = true

            ORDER BY Product2.Name

        ]) {

            ProductWrapper wrapper = new ProductWrapper();

            wrapper.selected = false;

            wrapper.alreadyAdded =
                existingEntries.contains(pbe.Id);

            wrapper.productId = pbe.Product2Id;

            wrapper.pricebookEntryId = pbe.Id;

            wrapper.productName = pbe.Product2.Name;

            wrapper.displayName = pbe.Product2.Name;

            wrapper.salesPrice = pbe.UnitPrice;

            wrapper.quantity = 1;

            wrapper.citiesCovered = pbe.Cities_Covered__c;

            wrapper.duration = pbe.Duration__c;

            wrapper.departureDate = pbe.Departure_Date__c;

            wrapper.description = '';

            results.add(wrapper);

        }

        return results;

    }

    //==========================================================================
    // Save Products
    //==========================================================================

    @AuraEnabled
    public static SaveResponse saveProducts(

        Id opportunityId,

        List<ProductWrapper> products

    ) {

        if(products == null || products.isEmpty()){

            throw new AuraHandledException(
                'No products selected.'
            );

        }

        if(!Schema.sObjectType.OpportunityLineItem.isCreateable()){

            throw new AuraHandledException(
                'You do not have permission to create Opportunity Products.'
            );

        }

        Opportunity opp = [

            SELECT
                Id,
                Pricebook2Id

            FROM Opportunity

            WHERE Id = :opportunityId

            LIMIT 1

        ];

        if(opp.Pricebook2Id == null){

            throw new AuraHandledException(
                'Please select a Price Book.'
            );

        }

        Set<Id> selectedPricebookEntries = new Set<Id>();

        for(ProductWrapper p : products){

            if(p.selected){

                selectedPricebookEntries.add(
                    p.pricebookEntryId
                );

            }

        }

        Map<Id,PricebookEntry> validEntries =
            new Map<Id,PricebookEntry>([

                SELECT
                    Id,
                    Pricebook2Id

                FROM PricebookEntry

                WHERE
                    Id IN :selectedPricebookEntries
                    AND Pricebook2Id = :opp.Pricebook2Id
                    AND IsActive = true

            ]);

        Set<Id> existingProducts = new Set<Id>();

        for(OpportunityLineItem oli : [

            SELECT PricebookEntryId

            FROM OpportunityLineItem

            WHERE OpportunityId = :opportunityId

        ]){

            existingProducts.add(
                oli.PricebookEntryId
            );

        }

        List<OpportunityLineItem> inserts =
            new List<OpportunityLineItem>();
                for(ProductWrapper p : products){

            if(!p.selected){
                continue;
            }

            if(existingProducts.contains(p.pricebookEntryId)){

                throw new AuraHandledException(
                    p.productName + ' is already added to this Opportunity.'
                );

            }

            if(!validEntries.containsKey(p.pricebookEntryId)){

                throw new AuraHandledException(
                    p.productName + ' does not belong to the selected Price Book.'
                );

            }

            if(String.isBlank(p.displayName)){

                throw new AuraHandledException(
                    p.productName + ' : Display Name is required.'
                );

            }

            if(p.quantity == null || p.quantity <= 0){

                throw new AuraHandledException(
                    p.productName + ' : Quantity should be greater than zero.'
                );

            }

            if(p.salesPrice == null || p.salesPrice <= 0){

                throw new AuraHandledException(
                    p.productName + ' : Sales Price should be greater than zero.'
                );

            }

            OpportunityLineItem oli = new OpportunityLineItem();

            oli.OpportunityId = opportunityId;

            oli.PricebookEntryId = p.pricebookEntryId;

            oli.Quantity = p.quantity;

            oli.UnitPrice = p.salesPrice;

            oli.Display_Name__c = p.displayName.trim();

            oli.Cities_Covered__c =
                String.isBlank(p.citiesCovered)
                ? null
                : p.citiesCovered.trim();

            oli.Duration__c =
                String.isBlank(p.duration)
                ? null
                : p.duration.trim();

            oli.Departure_Date__c = p.departureDate;

            oli.Description =
                String.isBlank(p.description)
                ? null
                : p.description.trim();

            inserts.add(oli);

        }

        if(inserts.isEmpty()){

            throw new AuraHandledException(
                'Please select at least one product.'
            );

        }

        SObjectAccessDecision decision =
            Security.stripInaccessible(
                AccessType.CREATABLE,
                inserts
            );

        insert (List<OpportunityLineItem>)decision.getRecords();

        SaveResponse response = new SaveResponse();

        response.inserted = inserts.size();

        return response;

    }

}