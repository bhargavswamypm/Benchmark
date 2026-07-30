/**
 * Read-only access to the reusable package option library. Nothing here
 * ever mutates Package_Library_Option__c / Package_Library_Hotel__c - the
 * builder only ever clones FROM these into the Opportunity-level objects
 * (see PackageOptionController.saveOptionToLibrary for the write path).
 *
 * No destination-based auto-filtering (unlike the old ItineraryLibraryController /
 * DestinationMatcher) - plain text search across all library records.
 */
public with sharing class PackageLibraryController {

    @AuraEnabled
    public static List<Package_Library_Option__c> searchOptionTemplates(String searchTerm) {
        String term = '%' + String.escapeSingleQuotes(
            String.isBlank(searchTerm) ? '' : searchTerm
        ) + '%';

        Set<Id> matchingByHotel = new Set<Id>();
        for (Package_Library_Hotel__c h : [
            SELECT Package_Library_Option__c
            FROM Package_Library_Hotel__c
            WHERE Destination__c LIKE :term OR Proposed_Hotel__c LIKE :term
        ]) {
            matchingByHotel.add(h.Package_Library_Option__c);
        }

        return [
            SELECT Id, Option_Label__c, Occupancy_Type__c, Package_Cost__c, GST_Percent__c,
                   (SELECT Destination__c, Proposed_Hotel__c, No_Of_Nights__c, Display_Order__c
                    FROM Package_Library_Hotel__r
                    ORDER BY Display_Order__c ASC)
            FROM Package_Library_Option__c
            WHERE Option_Label__c LIKE :term
               OR Occupancy_Type__c LIKE :term
               OR Id IN :matchingByHotel
            ORDER BY Option_Label__c ASC
            LIMIT 50
        ];
    }
}