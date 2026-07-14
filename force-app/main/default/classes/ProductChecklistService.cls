/**
 * Author: Bhargav
 * Purpose: Service class responsible for managing Product Checklist configuration.
 * Handles loading existing checklist configurations, grouping documents into categories
 * and buckets, validating user selections from LWC, and creating/updating/deleting
 * Checklist Master records based on product document requirements.
 * This class acts as the business logic layer between the Product Checklist LWC
 * and Salesforce database, supporting Mandatory, Any One, Optional, and Available
 * document requirement configurations.
 */
public with sharing class ProductChecklistService {

    //==========================================================================
    // Bucket Types
    //==========================================================================

    private static final String BUCKET_AVAILABLE  = 'AVAILABLE';
    private static final String BUCKET_MANDATORY  = 'MANDATORY';
    private static final String BUCKET_ANY_ONE    = 'ANY_ONE';
    private static final String BUCKET_OPTIONAL   = 'OPTIONAL';

    //==========================================================================
    // Requirement Rules
    //==========================================================================

    private static final String RULE_ALL       = 'ALL';
    private static final String RULE_ANY_ONE   = 'ANY_ONE';
    private static final String RULE_OPTIONAL  = 'OPTIONAL';

    private static final Integer DISPLAY_ORDER_INCREMENT = 10;

    //==========================================================================
    // PUBLIC METHODS
    //==========================================================================

public static ConfigurationResponse getConfiguration(Id productId) {

    if (productId == null) {
        throw new AuraHandledException('Product Id is required.');
    }

    Product2 product = [
    SELECT Id, Name
    FROM Product2
    WHERE Id = :productId
    LIMIT 1
];
    
    ConfigurationResponse response = new ConfigurationResponse();
	response.productId = product.Id;
	response.productName = product.Name;
    response.categories = buildCategoryResponse(productId);
    

    return response;
}

public static void saveConfiguration(
    Id productId,
    List<DocumentSelection> selections
){
    
    System.debug('Selections Size = ' + selections.size());

System.debug(JSON.serializePretty(selections));

    if(productId == null){
        throw new AuraHandledException('Product Id is required.');
    }

    if(selections == null){
        selections = new List<DocumentSelection>();
    }

    try{

        validateSelections(selections);

        processSelections(
            productId,
            selections
        );

    }
    catch(AuraHandledException ex){
        throw ex;
    }
    catch(Exception ex){
        throw new AuraHandledException(ex.getMessage());
    }

}

    //==========================================================================
    // WRAPPERS
    //==========================================================================

public class ConfigurationResponse {

    @AuraEnabled
    public String productName { get; set; }

    @AuraEnabled
    public Id productId { get; set; }

    @AuraEnabled
    public List<CategoryWrapper> categories { get; set; }

}

    public class CategoryWrapper{

        @AuraEnabled
        public String categoryName;

        @AuraEnabled
        public List<BucketWrapper> buckets =
            new List<BucketWrapper>();

    }

    public class BucketWrapper{

        @AuraEnabled
        public String bucketId;

        @AuraEnabled
        public String bucketType;

        @AuraEnabled
        public String title;

        @AuraEnabled
        public Integer groupNumber;

        @AuraEnabled
        public List<DocumentWrapper> documents =
            new List<DocumentWrapper>();

    }

    public class DocumentWrapper{

        @AuraEnabled
        public Id documentId;

        @AuraEnabled
        public Id checklistId;

        @AuraEnabled
        public String documentName;

        @AuraEnabled
        public Integer position;

    }

    /**
     * Payload received from LWC during Save.
     */
public class DocumentSelection {

    @AuraEnabled
    public Id documentId { get; set; }

    @AuraEnabled
    public String bucketType { get; set; }

    @AuraEnabled
    public Integer groupNumber { get; set; }

    @AuraEnabled
    public Integer position { get; set; }

}

    //==========================================================================
    // PRIVATE HELPERS
    //==========================================================================

    /**
     * Reply 3
     */
private static List<CategoryWrapper> buildCategoryResponse(Id productId) {

    /*
     * Existing Checklist Records
     */

    Map<Id, Checklist_Master__c> checklistByDocument =
        new Map<Id, Checklist_Master__c>();

    for (Checklist_Master__c checklist : [

        SELECT  Id,
                Document_Master__c,
                Requirement_Group__c,
                Requirement_Rule__c,
                Display_Order__c

        FROM Checklist_Master__c

        WHERE Product__c = :productId

    ]) {

        checklistByDocument.put(
            checklist.Document_Master__c,
            checklist
        );
    }

    /*
     * Category Map
     */

    Map<String, CategoryWrapper> categoryMap =
        new Map<String, CategoryWrapper>();

    /*
     * Load all active documents
     */

    for (Document_Master__c document : [

        SELECT  Id,
                Name,
                Document_Category__c,
                Active__c

        FROM Document_Master__c

        WHERE Active__c = true

        ORDER BY
            Document_Category__c,
            Name

    ]) {

        String categoryName = String.isBlank(document.Document_Category__c)
            ? 'Uncategorized'
            : document.Document_Category__c;

        if (!categoryMap.containsKey(categoryName)) {

            CategoryWrapper category = new CategoryWrapper();
            category.categoryName = categoryName;

            /*
             * Default Buckets
             */

            category.buckets.add(
                createBucket(
                    BUCKET_AVAILABLE,
                    'Available',
                    0
                )
            );

            category.buckets.add(
                createBucket(
                    BUCKET_MANDATORY,
                    'Mandatory',
                    0
                )
            );

            category.buckets.add(
                createBucket(
                    BUCKET_ANY_ONE,
                    'Choose Any One',
                    1
                )
            );

            category.buckets.add(
                createBucket(
                    BUCKET_OPTIONAL,
                    'Optional',
                    0
                )
            );

            categoryMap.put(categoryName, category);

        }

        CategoryWrapper category = categoryMap.get(categoryName);

        Checklist_Master__c existing =
            checklistByDocument.get(document.Id);

        DocumentWrapper wrapper = new DocumentWrapper();

        wrapper.documentId = document.Id;
        wrapper.documentName = document.Name;

        if (existing != null) {

            wrapper.checklistId = existing.Id;
            wrapper.position =
                existing.Display_Order__c == null
                ? 0
                : Integer.valueOf(existing.Display_Order__c);

        }

        /*
         * Decide bucket
         */

        if (existing == null) {

getBucket(
    category,
    BUCKET_AVAILABLE,
    0
).documents.add(wrapper);

        }
        else if (existing.Requirement_Rule__c == RULE_ALL) {

            category.buckets[1].documents.add(wrapper);

        }
        else if (existing.Requirement_Rule__c == RULE_OPTIONAL) {

getBucket(
    category,
    BUCKET_OPTIONAL,
    0
).documents.add(wrapper);

        }
        else {

            /*
             * ANY_ONE
             */

            Integer groupNumber = 1;

            if (!String.isBlank(existing.Requirement_Group__c)
                && existing.Requirement_Group__c.contains('_ALT_')) {

                List<String> splitValue =
                    existing.Requirement_Group__c.split('_ALT_');

                if (splitValue.size() == 2) {

                    try {

                        groupNumber =
                            Integer.valueOf(splitValue[1]);

                    }
                    catch (Exception e) {

                        groupNumber = 1;

                    }

                }

            }

getBucket(
    category,
    BUCKET_ANY_ONE,
    groupNumber
).documents.add(wrapper);

        }

    }

    /*
     * Sort categories alphabetically
     */

    List<String> categoryNames =
        new List<String>();

    categoryNames.addAll(categoryMap.keySet());

    categoryNames.sort();

    List<CategoryWrapper> result =
        new List<CategoryWrapper>();

    for (String categoryName : categoryNames) {

        result.add(
            categoryMap.get(categoryName)
        );

    }

    return result;

}

    /**
     * Reply 5
     */
private static void processSelections(
    Id productId,
    List<DocumentSelection> selections
){

    /*
     * Existing Checklist Records
     */
    Map<Id, Checklist_Master__c> existingChecklistMap =
        loadExistingChecklist(productId);

    /*
     * Document Masters
     */
    Map<Id, Document_Master__c> documentMap =
        loadDocuments(selections);

    List<Checklist_Master__c> insertList =
        new List<Checklist_Master__c>();

    List<Checklist_Master__c> updateList =
        new List<Checklist_Master__c>();

    Set<Id> processedDocumentIds =
        new Set<Id>();

    /*
     * Build Inserts / Updates
     */
    buildSaveLists(
        productId,
        selections,
        existingChecklistMap,
        documentMap,
        processedDocumentIds,
        insertList,
        updateList
    );

    /*
     * Delete removed records
     */
    List<Checklist_Master__c> deleteList =
        buildDeleteList(
            existingChecklistMap,
            processedDocumentIds
        );

    if(!insertList.isEmpty()){
        insert insertList;
    }

    if(!updateList.isEmpty()){
        update updateList;
    }

    if(!deleteList.isEmpty()){
        delete deleteList;
    }

}

    /**
     * Reply 6
     */
private static String getRequirementRule(String bucketType){

    if(bucketType == BUCKET_MANDATORY){
        return RULE_ALL;
    }

    if(bucketType == BUCKET_ANY_ONE){
        return RULE_ANY_ONE;
    }

    if(bucketType == BUCKET_OPTIONAL){
        return RULE_OPTIONAL;
    }

    throw new AuraHandledException(
        'Invalid Bucket Type : ' + bucketType
    );

}

    /**
     * Reply 6
     */
private static String getRequirementGroup(
    String category,
    String bucketType,
    Integer groupNumber
){

    if(String.isBlank(category)){
        category = 'GENERAL';
    }

    if(bucketType == BUCKET_ANY_ONE){

        if(groupNumber == null || groupNumber <= 0){
            groupNumber = 1;
        }

        return category + '_ALT_' + groupNumber;
    }

    return category;

}

    /**
     * Reply 6
     */
    private static Integer generateDisplayOrder(
        Integer position
    ){
        return position * DISPLAY_ORDER_INCREMENT;
    }

    /**
     * Reply 7
     */
private static void validateSelections(
    List<DocumentSelection> selections
){

    Set<Id> documentIds = new Set<Id>();

    for(DocumentSelection selection : selections){
        
    if (selection.bucketType == BUCKET_AVAILABLE) {
        continue;
    }
        
    System.debug('DocumentId = ' + selection.documentId);
    System.debug('BucketType = ' + selection.bucketType);
    System.debug('Group = ' + selection.groupNumber);
    System.debug('Position = ' + selection.position);
        if(selection.documentId == null){

            throw new AuraHandledException(
                'Document Id cannot be blank.'
            );

        }

        if(documentIds.contains(selection.documentId)){

            throw new AuraHandledException(
                'Duplicate document detected.'
            );

        }

        documentIds.add(selection.documentId);

        if(String.isBlank(selection.bucketType)){

            throw new AuraHandledException(
                'Bucket Type cannot be blank.'
            );

        }

        if(selection.bucketType != BUCKET_MANDATORY &&
           selection.bucketType != BUCKET_ANY_ONE &&
           selection.bucketType != BUCKET_OPTIONAL){

            throw new AuraHandledException(
                'Invalid Bucket Type : ' +
                selection.bucketType
            );

        }

    }

}
    
    private static String getBucketTitle(String bucketType, Integer groupNumber){

    if(bucketType == BUCKET_MANDATORY){
        return 'Mandatory';
    }

    if(bucketType == BUCKET_OPTIONAL){
        return 'Optional';
    }

    if(bucketType == BUCKET_ANY_ONE){

        return groupNumber == 1
            ? 'Choose Any One'
            : 'Choose Any One (' + groupNumber + ')';

    }

    if(bucketType == BUCKET_AVAILABLE){
        return 'Available';
    }

    return bucketType;

}

    /**
     * Reply 7
     */
    private static BucketWrapper createBucket(
        String bucketType,
        String title,
        Integer groupNumber
    ){

        BucketWrapper bucket = new BucketWrapper();

        bucket.bucketId =
            bucketType + '_' + String.valueOf(groupNumber);

        bucket.bucketType = bucketType;
        bucket.title = title;
        bucket.groupNumber = groupNumber;

        return bucket;

    }
    
    /**
 * Returns an existing bucket or creates one if it doesn't exist.
 */
private static BucketWrapper getBucket(
    CategoryWrapper category,
    String bucketType,
    Integer groupNumber
){

    for(BucketWrapper bucket : category.buckets){

        if(bucket.bucketType == bucketType &&
           bucket.groupNumber == groupNumber){

            return bucket;

        }

    }

    BucketWrapper bucket = createBucket(
        bucketType,
        getBucketTitle(bucketType, groupNumber),
        groupNumber
    );

    category.buckets.add(bucket);

    return bucket;

}
    
    private static Map<Id, Checklist_Master__c>
loadExistingChecklist(Id productId){

    Map<Id, Checklist_Master__c> result =
        new Map<Id, Checklist_Master__c>();

    for(Checklist_Master__c record : [

        SELECT  Id,
                Document_Master__c

        FROM Checklist_Master__c

        WHERE Product__c = :productId

    ]){

        result.put(
            record.Document_Master__c,
            record
        );

    }

    return result;

}
    
    private static Map<Id, Document_Master__c>
loadDocuments(
    List<DocumentSelection> selections
){

    Set<Id> ids = new Set<Id>();

    for(DocumentSelection selection : selections){

        ids.add(selection.documentId);

    }

    if(ids.isEmpty()){

        return new Map<Id, Document_Master__c>();

    }

    return new Map<Id, Document_Master__c>([

        SELECT  Id,
                Name,
                Document_Category__c

        FROM Document_Master__c

        WHERE Id IN :ids

    ]);

}
    
    private static void buildSaveLists(
    Id productId,
    List<DocumentSelection> selections,
    Map<Id, Checklist_Master__c> existingChecklistMap,
    Map<Id, Document_Master__c> documentMap,
    Set<Id> processedDocumentIds,
    List<Checklist_Master__c> insertList,
    List<Checklist_Master__c> updateList
){

    for(DocumentSelection selection : selections){

        Document_Master__c document = documentMap.get(selection.documentId);

        if(document == null){
            continue;
        }

        processedDocumentIds.add(document.Id);

        Checklist_Master__c existing =
            existingChecklistMap.get(document.Id);

        Checklist_Master__c record = buildChecklistRecord(
            productId,
            document,
            selection,
            existing
        );

        if(existing == null){
            insertList.add(record);
        }
        else{
            updateList.add(record);
        }

    }

}
    
    private static List<Checklist_Master__c> buildDeleteList(
    Map<Id, Checklist_Master__c> existingChecklistMap,
    Set<Id> processedDocumentIds
){

    List<Checklist_Master__c> deleteList =
        new List<Checklist_Master__c>();

    for(Checklist_Master__c record :
        existingChecklistMap.values()){

        if(!processedDocumentIds.contains(record.Document_Master__c)){

            deleteList.add(
                new Checklist_Master__c(
                    Id = record.Id
                )
            );

        }

    }

    return deleteList;

}
    
    private static Checklist_Master__c buildChecklistRecord(
    Id productId,
    Document_Master__c document,
    DocumentSelection selection,
    Checklist_Master__c existing
){

    Checklist_Master__c record =
        existing == null
        ? new Checklist_Master__c()
        : new Checklist_Master__c(Id = existing.Id);

    record.Name = document.Name;

    record.Product__c = productId;

    record.Document_Master__c = document.Id;

    record.Requirement_Rule__c =
        getRequirementRule(selection.bucketType);

    record.Requirement_Group__c =
        getRequirementGroup(
            document.Document_Category__c,
            selection.bucketType,
            selection.groupNumber
        );

record.Display_Order__c =
    generateDisplayOrder(
        selection.bucketType,
        selection.groupNumber,
        selection.position
    );

    record.Active__c = true;

    return record;

}
    
private static Integer generateDisplayOrder(
    String bucketType,
    Integer groupNumber,
    Integer position
){

    if(position == null){
        position = 1;
    }

    Integer baseValue;

    if(bucketType == BUCKET_MANDATORY){

        baseValue = 0;

    }
    else if(bucketType == BUCKET_ANY_ONE){

        if(groupNumber == null){
            groupNumber = 1;
        }

        baseValue = groupNumber * 1000;

    }
    else{

        baseValue = 9000;

    }

    return baseValue + (position * 10);

}
    
    private static Integer getAlternativeGroupNumber(
    String requirementGroup
){

    if(String.isBlank(requirementGroup)){
        return 1;
    }

    if(!requirementGroup.contains('_ALT_')){
        return 1;
    }

    List<String> parts =
        requirementGroup.split('_ALT_');

    if(parts.size() != 2){
        return 1;
    }

    try{

        return Integer.valueOf(parts[1]);

    }
    catch(Exception e){

        return 1;

    }

}
    
    
    
    

}