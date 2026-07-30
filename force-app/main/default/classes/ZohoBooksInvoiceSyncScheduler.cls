/**
 * Schedules ZohoBooksInvoiceSyncBatch to run periodically.
 *
 * One-time setup (Anonymous Apex), e.g. every hour on the hour:
 *   System.schedule('Zoho Books Invoice Sync - Hourly', '0 0 * * * ?', new ZohoBooksInvoiceSyncScheduler());
 *
 * Or nightly at 2am:
 *   System.schedule('Zoho Books Invoice Sync - Nightly', '0 0 2 * * ?', new ZohoBooksInvoiceSyncScheduler());
 */
public with sharing class ZohoBooksInvoiceSyncScheduler {


}