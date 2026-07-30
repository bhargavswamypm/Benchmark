/**
 * Reads connection settings from the Zoho_Books_Config__mdt custom metadata
 * type so the Organization Id (and any future settings) are configurable
 * per-org without a code deployment.
 */
public with sharing class ZohoBooksConfigSelector {

    public class ConfigException extends Exception {}

    private static Zoho_Books_Config__mdt cachedConfig;

    public static Zoho_Books_Config__mdt getConfig() {
        if (cachedConfig == null) {
            cachedConfig = Zoho_Books_Config__mdt.getInstance('Default');
        }
        if (cachedConfig == null) {
            throw new ConfigException('No Zoho_Books_Config__mdt record named "Default" was found. ' +
                'Create one under Setup > Custom Metadata Types > Zoho Books Config.');
        }
        return cachedConfig;
    }

    public static String getOrganizationId() {
        String orgId = getConfig().Organization_Id__c;
        if (String.isBlank(orgId)) {
            throw new ConfigException('Organization_Id__c is not set on the Zoho_Books_Config__mdt "Default" record.');
        }
        return orgId;
    }

    public static Integer getBatchSize() {
        Decimal size = getConfig().Batch_Size__c;
        return size == null ? 20 : size.intValue();
    }
}