/**
 * Author: Bhargav
 * Purpose: Controller class that manages Product Checklist configuration functionality.
 * Provides Lightning component access to retrieve existing checklist configuration and save selected document requirements for products.
 */
public with sharing class ProductChecklistController {

    @AuraEnabled(cacheable=false)
    public static ProductChecklistService.ConfigurationResponse getConfiguration(
        Id productId
    ){
        return ProductChecklistService.getConfiguration(productId);
    }

    @AuraEnabled
    public static void saveConfiguration(
        Id productId,
        List<ProductChecklistService.DocumentSelection> selections
    ){
        ProductChecklistService.saveConfiguration(
            productId,
            selections
        );
    }

}