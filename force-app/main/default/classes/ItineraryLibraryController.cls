/**
 * Read-only access to the reusable itinerary library. Nothing in this class
 * ever mutates Itinerary_Library_Day__c / Itinerary_Library_Activity__c -
 * the builder only ever clones from these into the Quote-level objects.
 */
public with sharing class ItineraryLibraryController {

    @AuraEnabled(cacheable=true)
    public static DestinationMatcher.DetectionResult getDetectedDestinations(Id quoteId) {
        return DestinationMatcher.detectForQuote(quoteId);
    }

    @AuraEnabled(cacheable=true)
    public static List<Itinerary_Library_Day__c> searchDayTemplates(
        List<String> countries, String searchTerm
    ) {
        String term = '%' + String.escapeSingleQuotes(
            String.isBlank(searchTerm) ? '' : searchTerm
        ) + '%';

        String query =
            'SELECT Id, Title__c, Country__c, City__c, Default_Meals__c, ' +
            '       Default_Overnight_Location__c, Notes__c, ' +
            '       (SELECT Id, Activity_Description__c, Sequence__c ' +
            '        FROM Itinerary_Library_Activity__r ' +
            '        ORDER BY Sequence__c ASC) ' +
            'FROM Itinerary_Library_Day__c ' +
            'WHERE (Title__c LIKE :term OR City__c LIKE :term) ';

        if (countries != null && !countries.isEmpty()) {
            query += 'AND Country__c IN :countries ';
        }
        query += 'ORDER BY Country__c, City__c, Title__c LIMIT 50';

        return Database.query(query);
    }

    @AuraEnabled(cacheable=true)
    public static List<Itinerary_Library_Activity__c> searchActivities(
        List<String> countries, String searchTerm
    ) {
        String term = '%' + String.escapeSingleQuotes(
            String.isBlank(searchTerm) ? '' : searchTerm
        ) + '%';

        String query =
            'SELECT Id, Activity_Description__c, Sequence__c, Country__c, City__c ' +
            'FROM Itinerary_Library_Activity__c ' +
            'WHERE Activity_Description__c LIKE :term ';

        if (countries != null && !countries.isEmpty()) {
            query += 'AND Country__c IN :countries ';
        }
        query += 'ORDER BY Activity_Description__c LIMIT 50';

        return Database.query(query);
    }
}