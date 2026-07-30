/**
 * Orchestrates sending a single Invoice__c to Zoho Books:
 *   1. Resolve (or create) the Zoho customer for the invoice's account
 *   2. Build line items from Invoice_Line_Item__c children
 *   3. Create the invoice in Zoho Books
 *   4. Write the returned IDs back onto Invoice__c
 *
 * ============================================================
 * SCHEMA ASSUMPTIONS — verify/rename before deploying:
 *   Invoice__c
 *     - Account__c            (Lookup to Account)
 *     - Invoice_Date__c       (Date)
 *     - Due_Date__c           (Date)
 *     - Zoho_Billing_Email__c (Text/Formula — the email to bill; point this
 *                               at wherever the customer's email actually lives,
 *                               e.g. a formula off the Account's primary contact)
 *   Invoice_Line_Item__c (child of Invoice__c)
 *     - Invoice__c    (Master-Detail or Lookup to Invoice__c)
 *     - Product_Name__c (Text — line description)
 *     - Quantity__c     (Number)
 *     - Unit_Price__c   (Currency)
 * If your actual API names differ, this is the one file to edit —
 * every field reference lives in the two SOQL queries below.
 * ============================================================
 */
public with sharing class InvoiceZohoSyncController {

}