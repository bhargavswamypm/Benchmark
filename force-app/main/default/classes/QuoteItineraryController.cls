/**
 * Read/save for the Quote-level itinerary (Quote_Itinerary_Day__c and its
 * child Quote_Itinerary_Activity__c). Save is keyed by a client-generated
 * localId (either a real record Id, or "local_..." for unsaved rows) rather
 * than relying on list position, so day/activity matching stays correct
 * even if upsert doesn't preserve input order.
 */
public with sharing class QuoteItineraryController {

    public class DayWrapper {
        @AuraEnabled public String localId;
        @AuraEnabled public Integer dayNumber;
        @AuraEnabled public String dayDate;      // ISO date string, e.g. "2026-10-20"
        @AuraEnabled public String title;
        @AuraEnabled public List<String> meals;
        @AuraEnabled public String overnightLocation;
        @AuraEnabled public String notes;
        @AuraEnabled public Boolean isDeleted;
        @AuraEnabled public List<ActivityWrapper> activities;
    }

    public class ActivityWrapper {
        @AuraEnabled public String localId;
        @AuraEnabled public Decimal sequence;
        @AuraEnabled public String description;
        @AuraEnabled public Boolean isDeleted;
    }

    @AuraEnabled
    public static List<Quote_Itinerary_Day__c> getItinerary(Id quoteId) {
        return [
            SELECT Id, Day_Number__c, Day_Date__c, Title__c, Meals__c,
                   Overnight_Location__c, Notes__c,
                   (SELECT Id, Sequence__c, Activity_Description__c
                    FROM Quote_Itinerary_Activity__r
                    ORDER BY Sequence__c ASC)
            FROM Quote_Itinerary_Day__c
            WHERE Quote__c = :quoteId
            ORDER BY Day_Number__c ASC
        ];
    }

    @AuraEnabled
    public static void saveItinerary(Id quoteId, String daysJson) {
        List<DayWrapper> days = (List<DayWrapper>) JSON.deserialize(daysJson, List<DayWrapper>.class);

        List<Quote_Itinerary_Day__c> daysToUpsert = new List<Quote_Itinerary_Day__c>();
        List<Quote_Itinerary_Day__c> daysToDelete = new List<Quote_Itinerary_Day__c>();

        // Keyed maps so activity processing below never depends on list order.
        Map<String, DayWrapper> localIdToWrapper = new Map<String, DayWrapper>();
        Map<String, Quote_Itinerary_Day__c> localIdToRecord = new Map<String, Quote_Itinerary_Day__c>();

        for (DayWrapper d : days) {
            Boolean isExistingRecord = !d.localId.startsWith('local_');

            if (d.isDeleted == true) {
                if (isExistingRecord) {
                    daysToDelete.add(new Quote_Itinerary_Day__c(Id = d.localId));
                }
                continue; // skip deleted local-only rows entirely, nothing to persist
            }

            Quote_Itinerary_Day__c rec = isExistingRecord
                ? new Quote_Itinerary_Day__c(Id = d.localId)
                : new Quote_Itinerary_Day__c(Quote__c = quoteId);
            rec.name = d.title;
            rec.Day_Number__c = d.dayNumber;
            rec.Day_Date__c = String.isNotBlank(d.dayDate) ? Date.valueOf(d.dayDate) : null;
            rec.Title__c = d.title;
            rec.Meals__c = (d.meals != null && !d.meals.isEmpty())
                ? String.join(d.meals, ';')
                : null;
            rec.Overnight_Location__c = d.overnightLocation;
            rec.Notes__c = d.notes;

            daysToUpsert.add(rec);
            localIdToWrapper.put(d.localId, d);
            localIdToRecord.put(d.localId, rec);
        }

        // Cascade delete via Master-Detail cleans up child activities automatically.
        if (!daysToDelete.isEmpty()) {
            delete daysToDelete;
        }

        if (!daysToUpsert.isEmpty()) {
            upsert daysToUpsert; // populates Id in place on the same record instances
        }

        List<Quote_Itinerary_Activity__c> actsToUpsert = new List<Quote_Itinerary_Activity__c>();
        List<Quote_Itinerary_Activity__c> actsToDelete = new List<Quote_Itinerary_Activity__c>();

        for (String localId : localIdToWrapper.keySet()) {
            DayWrapper d = localIdToWrapper.get(localId);
            if (d.activities == null || d.activities.isEmpty()) {
                continue;
            }

            Quote_Itinerary_Day__c savedDay = localIdToRecord.get(localId); // has real Id post-upsert

            for (ActivityWrapper a : d.activities) {
                Boolean isExistingActivity = !a.localId.startsWith('local_');

                if (a.isDeleted == true) {
                    if (isExistingActivity) {
                        actsToDelete.add(new Quote_Itinerary_Activity__c(Id = a.localId));
                    }
                    continue;
                }

                Quote_Itinerary_Activity__c act = isExistingActivity
                    ? new Quote_Itinerary_Activity__c(Id = a.localId)
                    : new Quote_Itinerary_Activity__c(Quote_Itinerary_Day__c = savedDay.Id);
                act.name = a.description;
                act.Sequence__c = a.sequence;
                act.Activity_Description__c = a.description;
                actsToUpsert.add(act);
            }
        }

        if (!actsToDelete.isEmpty()) {
            delete actsToDelete;
        }
        if (!actsToUpsert.isEmpty()) {
            upsert actsToUpsert;
        }
    }
}