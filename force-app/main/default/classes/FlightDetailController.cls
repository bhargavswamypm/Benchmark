/**
 * Read/save for Opportunity-level flight legs (Flight_Detail__c) - flat,
 * not nested under a package option. Same localId-keyed save pattern as
 * PackageOptionController, minus the nested-child complexity.
 *
 * Also exposes search over Flight_Route_Library__c - reusable route info
 * (sector/from/to/flight number) without dates, since dates differ on
 * every proposal and aren't worth templating.
 */
public with sharing class FlightDetailController {

    public class FlightWrapper {
        @AuraEnabled public String localId;
        @AuraEnabled public String sector;
        @AuraEnabled public String fromCity;
        @AuraEnabled public String toCity;
        @AuraEnabled public String flightNumber;
        @AuraEnabled public String departureDate;   // ISO date string
        @AuraEnabled public String departureTime;   // free text, e.g. "23:45"
        @AuraEnabled public String arrivalDate;      // ISO date string
        @AuraEnabled public String arrivalTime;      // free text
        @AuraEnabled public Decimal sequence;
        @AuraEnabled public Boolean isDeleted;
    }

    @AuraEnabled
    public static List<Flight_Detail__c> getFlights(Id opportunityId) {
        return [
            SELECT Id, Sector__c, From_City__c, To_City__c, Flight_Number__c,
                   Departure_Date__c, Departure_Time__c, Arrival_Date__c, Arrival_Time__c,
                   Sequence__c
            FROM Flight_Detail__c
            WHERE Opportunity__c = :opportunityId
            ORDER BY Sequence__c ASC
        ];
    }

    @AuraEnabled
    public static void saveFlights(Id opportunityId, String flightsJson) {
        List<FlightWrapper> flights = (List<FlightWrapper>) JSON.deserialize(flightsJson, List<FlightWrapper>.class);

        List<Flight_Detail__c> toUpsert = new List<Flight_Detail__c>();
        List<Flight_Detail__c> toDelete = new List<Flight_Detail__c>();

        for (FlightWrapper f : flights) {
            Boolean isExistingRecord = !f.localId.startsWith('local_');

            if (f.isDeleted == true) {
                if (isExistingRecord) {
                    toDelete.add(new Flight_Detail__c(Id = f.localId));
                }
                continue;
            }

            Flight_Detail__c rec = isExistingRecord
                ? new Flight_Detail__c(Id = f.localId)
                : new Flight_Detail__c(Opportunity__c = opportunityId);
            rec.Sector__c = f.sector;
            rec.From_City__c = f.fromCity;
            rec.To_City__c = f.toCity;
            rec.Flight_Number__c = f.flightNumber;
            rec.Departure_Date__c = String.isNotBlank(f.departureDate) ? Date.valueOf(f.departureDate) : null;
            rec.Departure_Time__c = f.departureTime;
            rec.Arrival_Date__c = String.isNotBlank(f.arrivalDate) ? Date.valueOf(f.arrivalDate) : null;
            rec.Arrival_Time__c = f.arrivalTime;
            rec.Sequence__c = f.sequence;
            toUpsert.add(rec);
        }

        if (!toDelete.isEmpty()) {
            delete toDelete;
        }
        if (!toUpsert.isEmpty()) {
            upsert toUpsert;
        }
    }

    @AuraEnabled
    public static List<Flight_Route_Library__c> searchFlightRoutes(String searchTerm) {
        String term = '%' + String.escapeSingleQuotes(
            String.isBlank(searchTerm) ? '' : searchTerm
        ) + '%';

        return [
            SELECT Id, Sector__c, From_City__c, To_City__c, Flight_Number__c
            FROM Flight_Route_Library__c
            WHERE Sector__c LIKE :term
               OR From_City__c LIKE :term
               OR To_City__c LIKE :term
               OR Flight_Number__c LIKE :term
            ORDER BY Sector__c ASC
            LIMIT 50
        ];
    }

    public class LibraryRouteSaveResult {
        @AuraEnabled public Id libraryRouteId;
        @AuraEnabled public Boolean wasCreated;
    }

    /**
     * Saves this flight leg's route (sector/from/to/flight number only, no
     * dates) into the reusable route library. Dedupes by CONTENT (sector,
     * from, to, flight number) rather than tracking which source record
     * created the entry - a match updates the existing library record; no
     * match inserts a new one.
     */
    @AuraEnabled
    public static LibraryRouteSaveResult saveRouteToLibrary(Id flightDetailId) {
        Flight_Detail__c source = [
            SELECT Id, Sector__c, From_City__c, To_City__c, Flight_Number__c
            FROM Flight_Detail__c
            WHERE Id = :flightDetailId
            LIMIT 1
        ];

        List<Flight_Route_Library__c> matches = [
            SELECT Id
            FROM Flight_Route_Library__c
            WHERE Sector__c = :source.Sector__c
              AND From_City__c = :source.From_City__c
              AND To_City__c = :source.To_City__c
              AND Flight_Number__c = :source.Flight_Number__c
            LIMIT 1
        ];

        Flight_Route_Library__c route;
        Boolean wasCreated;

        if (!matches.isEmpty()) {
            route = new Flight_Route_Library__c(
                Id = matches[0].Id,
                Sector__c = source.Sector__c,
                From_City__c = source.From_City__c,
                To_City__c = source.To_City__c,
                Flight_Number__c = source.Flight_Number__c
            );
            update route;
            wasCreated = false;
        } else {
            route = new Flight_Route_Library__c(
                Sector__c = source.Sector__c,
                From_City__c = source.From_City__c,
                To_City__c = source.To_City__c,
                Flight_Number__c = source.Flight_Number__c
            );
            insert route;
            wasCreated = true;
        }

        LibraryRouteSaveResult result = new LibraryRouteSaveResult();
        result.libraryRouteId = route.Id;
        result.wasCreated = wasCreated;
        return result;
    }
}