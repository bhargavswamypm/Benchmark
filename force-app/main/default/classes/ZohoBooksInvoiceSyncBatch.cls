/**
 * Pulls current invoice/payment status from Zoho Books for every
 * Opportunity that has a Zoho Invoice Id populated, and writes the
 * result back onto the Opportunity.
 *
 * Run manually:   Database.executeBatch(new ZohoBooksInvoiceSyncBatch());
 * Run on schedule: see ZohoBooksInvoiceSyncScheduler.
 */
public with sharing class ZohoBooksInvoiceSyncBatch {

  
}