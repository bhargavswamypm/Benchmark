/**
 * Detects which countries/cities are "in play" for a Quote by reading the
 * free-text Countries_Covered__c / Cities_Covered__c fields on each Product2
 * attached via QuoteLineItem, then resolving those free-text tokens against
 * the controlled picklist values used on Itinerary_Library_Day__c.
 *
 * Matching is two-layer:
 *   1. Normalize (trim/lowercase/collapse whitespace) + substring match
 *      against the library's canonical picklist values. Catches casing,
 *      stray punctuation, and delimiter noise for free.
 *   2. Fall back to Destination_Synonym__mdt for genuine spelling variants
 *      ("Viet Nam" -> "Vietnam") that normalization alone can't bridge.
 *
 * Tokens that resolve to nothing are silently dropped - the caller treats
 * the result as a *default filter*, not a hard constraint, so an empty or
 * partial detection never blocks a rep from searching the library manually.
 */
public with sharing class DestinationMatcher {

    // Splits on comma, semicolon, slash, pipe, the word "and", or "&" - case-insensitive.
    // Source data is known to mix delimiters inconsistently across records.
    private static final Pattern DELIMITER_PATTERN =
        Pattern.compile('(?i),|;|/|\\||\\band\\b|&');

    public class DetectionResult {
        @AuraEnabled public List<String> countries = new List<String>();
        @AuraEnabled public List<String> cities = new List<String>();
    }

    public static DetectionResult detectForQuote(Id quoteId) {
        DetectionResult result = new DetectionResult();
        if (quoteId == null) {
            return result;
        }

        List<QuoteLineItem> lineItems = [
            SELECT Product2.Countries_Covered__c, Product2.Cities_Covered__c
            FROM QuoteLineItem
            WHERE QuoteId = :quoteId
            AND Product2Id != null
        ];

        if (lineItems.isEmpty()) {
            return result;
        }

        Set<String> canonicalCountries = getCanonicalPicklistValues(
            'Itinerary_Library_Day__c', 'Country__c'
        );
        Set<String> canonicalCities = getCanonicalPicklistValues(
            'Itinerary_Library_Day__c', 'City__c'
        );

        Map<String, String> countrySynonyms = new Map<String, String>();
        Map<String, String> citySynonyms = new Map<String, String>();
        for (Destination_Synonym__mdt syn : [
            SELECT Canonical_Value__c, Keyword__c, Type__c
            FROM Destination_Synonym__mdt
        ]) {
            if (String.isBlank(syn.Keyword__c) || String.isBlank(syn.Canonical_Value__c)) {
                continue;
            }
            String key = normalize(syn.Keyword__c);
            if (syn.Type__c == 'Country') {
                countrySynonyms.put(key, syn.Canonical_Value__c);
            } else if (syn.Type__c == 'City') {
                citySynonyms.put(key, syn.Canonical_Value__c);
            }
        }

        Set<String> detectedCountries = new Set<String>();
        Set<String> detectedCities = new Set<String>();

        for (QuoteLineItem li : lineItems) {
            if (String.isNotBlank(li.Product2.Countries_Covered__c)) {
                detectedCountries.addAll(resolveTokens(
                    li.Product2.Countries_Covered__c, canonicalCountries, countrySynonyms
                ));
            }
            if (String.isNotBlank(li.Product2.Cities_Covered__c)) {
                detectedCities.addAll(resolveTokens(
                    li.Product2.Cities_Covered__c, canonicalCities, citySynonyms
                ));
            }
        }

        result.countries = new List<String>(detectedCountries);
        result.cities = new List<String>(detectedCities);
        return result;
    }

    private static Set<String> resolveTokens(
        String rawText, Set<String> canonicalValues, Map<String, String> synonyms
    ) {
        Set<String> resolved = new Set<String>();
        List<String> rawTokens = DELIMITER_PATTERN.split(rawText);

        for (String rawToken : rawTokens) {
            String token = normalize(rawToken);
            if (String.isBlank(token)) {
                continue;
            }

            String matched = null;

            // Layer 1: normalized substring match against canonical values
            for (String canonical : canonicalValues) {
                String normCanonical = normalize(canonical);
                if (String.isBlank(normCanonical)) {
                    continue;
                }
                if (token.contains(normCanonical) || normCanonical.contains(token)) {
                    matched = canonical;
                    break;
                }
            }

            // Layer 2: synonym fallback for real spelling variants
            if (matched == null && synonyms.containsKey(token)) {
                matched = synonyms.get(token);
            }

            if (matched != null) {
                resolved.add(matched);
            }
        }
        return resolved;
    }

    private static String normalize(String s) {
        if (s == null) {
            return '';
        }
        return s.trim().toLowerCase()
            .replaceAll('\\s+', ' ')
            .replaceAll('[.,]+$', '');
    }

    private static Set<String> getCanonicalPicklistValues(String objectApiName, String fieldApiName) {
        Set<String> values = new Set<String>();
        Schema.SObjectType sType = Schema.getGlobalDescribe().get(objectApiName);
        if (sType == null) {
            return values;
        }
        Schema.DescribeFieldResult fieldResult =
            sType.getDescribe().fields.getMap().get(fieldApiName).getDescribe();
        for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }
}