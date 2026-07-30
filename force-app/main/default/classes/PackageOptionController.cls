/**
 * Read/save for the Opportunity-level package options (Tour_Package_Option__c)
 * and their nested hotel rows (Tour_Hotel_Detail__c). Save is keyed by a
 * client-generated localId (either a real record Id, or "local_..." for
 * unsaved rows) rather than relying on list position, so option/hotel
 * matching stays correct even if upsert doesn't preserve input order.
 *
 * Mirrors the pattern used by QuoteItineraryController.
 */
public with sharing class PackageOptionController {

    public class OptionWrapper {
        @AuraEnabled public String localId;
        @AuraEnabled public String optionLabel;
        @AuraEnabled public String occupancyType;
        @AuraEnabled public Decimal packageCost;
        @AuraEnabled public Decimal gstPercent;
        @AuraEnabled public Decimal displayOrder;
        @AuraEnabled public Boolean isDeleted;
        @AuraEnabled public List<HotelWrapper> hotels;
    }

    public class HotelWrapper {
        @AuraEnabled public String localId;
        @AuraEnabled public String destination;
        @AuraEnabled public String proposedHotel;
        @AuraEnabled public Decimal noOfNights;
        @AuraEnabled public Decimal displayOrder;
        @AuraEnabled public Boolean isDeleted;
    }

    @AuraEnabled
    public static List<Tour_Package_Option__c> getPackageOptions(Id opportunityId) {
        return [
            SELECT Id, Option_Label__c, Occupancy_Type__c, Package_Cost__c,
                   GST_Percent__c, Display_Order__c,
                   (SELECT Id, Destination__c, Proposed_Hotel__c, No_Of_Nights__c, Display_Order__c
                    FROM Tour_Hotel_Detail__r
                    ORDER BY Display_Order__c ASC)
            FROM Tour_Package_Option__c
            WHERE Opportunity__c = :opportunityId
            ORDER BY Display_Order__c ASC
        ];
    }

    @AuraEnabled
    public static void savePackageOptions(Id opportunityId, String optionsJson) {
        List<OptionWrapper> options = (List<OptionWrapper>) JSON.deserialize(optionsJson, List<OptionWrapper>.class);

        List<Tour_Package_Option__c> optionsToUpsert = new List<Tour_Package_Option__c>();
        List<Tour_Package_Option__c> optionsToDelete = new List<Tour_Package_Option__c>();

        // Keyed maps so hotel processing below never depends on list order.
        Map<String, OptionWrapper> localIdToWrapper = new Map<String, OptionWrapper>();
        Map<String, Tour_Package_Option__c> localIdToRecord = new Map<String, Tour_Package_Option__c>();

        for (OptionWrapper o : options) {
            Boolean isExistingRecord = !o.localId.startsWith('local_');

            if (o.isDeleted == true) {
                if (isExistingRecord) {
                    optionsToDelete.add(new Tour_Package_Option__c(Id = o.localId));
                }
                continue; // skip deleted local-only rows entirely, nothing to persist
            }

            Tour_Package_Option__c rec = isExistingRecord
                ? new Tour_Package_Option__c(Id = o.localId)
                : new Tour_Package_Option__c(Opportunity__c = opportunityId);
            rec.Option_Label__c = o.optionLabel;
            rec.Occupancy_Type__c = o.occupancyType;
            rec.Package_Cost__c = o.packageCost;
            rec.GST_Percent__c = o.gstPercent;
            rec.Display_Order__c = o.displayOrder;

            optionsToUpsert.add(rec);
            localIdToWrapper.put(o.localId, o);
            localIdToRecord.put(o.localId, rec);
        }

        // Cascade delete via Master-Detail cleans up nested hotel rows automatically.
        if (!optionsToDelete.isEmpty()) {
            delete optionsToDelete;
        }

        if (!optionsToUpsert.isEmpty()) {
            upsert optionsToUpsert; // populates Id in place on the same record instances
        }

        List<Tour_Hotel_Detail__c> hotelsToUpsert = new List<Tour_Hotel_Detail__c>();
        List<Tour_Hotel_Detail__c> hotelsToDelete = new List<Tour_Hotel_Detail__c>();

        for (String localId : localIdToWrapper.keySet()) {
            OptionWrapper o = localIdToWrapper.get(localId);
            if (o.hotels == null || o.hotels.isEmpty()) {
                continue;
            }

            Tour_Package_Option__c savedOption = localIdToRecord.get(localId); // has real Id post-upsert

            for (HotelWrapper h : o.hotels) {
                Boolean isExistingHotel = !h.localId.startsWith('local_');

                if (h.isDeleted == true) {
                    if (isExistingHotel) {
                        hotelsToDelete.add(new Tour_Hotel_Detail__c(Id = h.localId));
                    }
                    continue;
                }

                Tour_Hotel_Detail__c hotel = isExistingHotel
                    ? new Tour_Hotel_Detail__c(Id = h.localId)
                    : new Tour_Hotel_Detail__c(
                        Opportunity__c = opportunityId,
                        Tour_Package_Option__c = savedOption.Id
                    );
                hotel.Destination__c = h.destination;
                hotel.Proposed_Hotel__c = h.proposedHotel;
                hotel.No_Of_Nights__c = h.noOfNights;
                hotel.Display_Order__c = h.displayOrder;
                hotelsToUpsert.add(hotel);
            }
        }

        if (!hotelsToDelete.isEmpty()) {
            delete hotelsToDelete;
        }
        if (!hotelsToUpsert.isEmpty()) {
            upsert hotelsToUpsert;
        }
    }

    public class LibrarySaveResult {
        @AuraEnabled public Id libraryOptionId;
        @AuraEnabled public Boolean wasCreated;
    }

    /**
     * Clones a single option (identified by its real Id) and its hotel rows
     * into the reusable library objects. Dedupes by CONTENT (label,
     * occupancy type, and cost) rather than tracking which source record
     * created the entry - so retyping the same option on a different record
     * and saving it still lands on the same library entry instead of
     * creating a duplicate. A match updates the existing entry (and
     * re-syncs its hotel rows); no match inserts a new one.
     */
    @AuraEnabled
    public static LibrarySaveResult saveOptionToLibrary(Id packageOptionId) {
        Tour_Package_Option__c source = [
            SELECT Id, Option_Label__c, Occupancy_Type__c, Package_Cost__c, GST_Percent__c,
                   (SELECT Destination__c, Proposed_Hotel__c, No_Of_Nights__c, Display_Order__c
                    FROM Tour_Hotel_Detail__r
                    ORDER BY Display_Order__c ASC)
            FROM Tour_Package_Option__c
            WHERE Id = :packageOptionId
            LIMIT 1
        ];

        List<Package_Library_Option__c> matches = [
            SELECT Id
            FROM Package_Library_Option__c
            WHERE Option_Label__c = :source.Option_Label__c
              AND Occupancy_Type__c = :source.Occupancy_Type__c
              AND Package_Cost__c = :source.Package_Cost__c
            LIMIT 1
        ];

        Package_Library_Option__c libOption;
        Boolean wasCreated;

        if (!matches.isEmpty()) {
            libOption = new Package_Library_Option__c(
                Id = matches[0].Id,
                Option_Label__c = source.Option_Label__c,
                Occupancy_Type__c = source.Occupancy_Type__c,
                Package_Cost__c = source.Package_Cost__c,
                GST_Percent__c = source.GST_Percent__c
            );
            update libOption;

            delete [
                SELECT Id FROM Package_Library_Hotel__c
                WHERE Package_Library_Option__c = :libOption.Id
            ];
            wasCreated = false;
        } else {
            libOption = new Package_Library_Option__c(
                Option_Label__c = source.Option_Label__c,
                Occupancy_Type__c = source.Occupancy_Type__c,
                Package_Cost__c = source.Package_Cost__c,
                GST_Percent__c = source.GST_Percent__c
            );
            insert libOption;
            wasCreated = true;
        }

        List<Package_Library_Hotel__c> libHotels = new List<Package_Library_Hotel__c>();
        for (Tour_Hotel_Detail__c h : source.Tour_Hotel_Detail__r) {
            libHotels.add(new Package_Library_Hotel__c(
                Package_Library_Option__c = libOption.Id,
                Destination__c = h.Destination__c,
                Proposed_Hotel__c = h.Proposed_Hotel__c,
                No_Of_Nights__c = h.No_Of_Nights__c,
                Display_Order__c = h.Display_Order__c
            ));
        }
        if (!libHotels.isEmpty()) {
            insert libHotels;
        }

        LibrarySaveResult result = new LibrarySaveResult();
        result.libraryOptionId = libOption.Id;
        result.wasCreated = wasCreated;
        return result;
    }
}