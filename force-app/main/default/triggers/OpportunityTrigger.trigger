trigger OpportunityTrigger on Opportunity (before Update,after update) {

if (Trigger.isBefore && Trigger.isUpdate) {

    Set<Id> accountIds = new Set<Id>();

    // Find Opportunities whose stage changed to Documents Requested
    for (Opportunity opp : Trigger.new) {
        Opportunity oldOpp = Trigger.oldMap.get(opp.Id);

        if (opp.StageName == 'Documents Requested' &&
            oldOpp.StageName != 'Documents Requested' &&
            opp.AccountId != null) {
            accountIds.add(opp.AccountId);
        }
    }

    if (!accountIds.isEmpty()) {

        // Map Account Id -> Contacts without Email
        Map<Id, List<Contact>> accountContactMap = new Map<Id, List<Contact>>();

        for (Contact con : [
            SELECT Id, Name, Email, AccountId
            FROM Contact
            WHERE AccountId IN :accountIds
        ]) {

            if (String.isBlank(con.Email)) {

                if (!accountContactMap.containsKey(con.AccountId)) {
                    accountContactMap.put(con.AccountId, new List<Contact>());
                }

                accountContactMap.get(con.AccountId).add(con);
            }
        }

        // Throw validation error
        for (Opportunity opp : Trigger.new) {

            Opportunity oldOpp = Trigger.oldMap.get(opp.Id);

            if (opp.StageName == 'Documents Requested' &&
                oldOpp.StageName != 'Documents Requested' &&
                opp.AccountId != null &&
                accountContactMap.containsKey(opp.AccountId)) {

                List<String> contactNames = new List<String>();

                for (Contact con : accountContactMap.get(opp.AccountId)) {
                    contactNames.add(con.Name);
                }

                opp.addError(
                    'The following contacts do not have an email address: ' +
                    String.join(contactNames, ', ') +
                    '. Please update their email before moving the Opportunity to Documents Requested.'
                );
            }
        }
    }
}
    
    if (Trigger.isAfter && Trigger.isUpdate) {

        for (Opportunity opp : Trigger.new) {

            Opportunity oldOpp = Trigger.oldMap.get(opp.Id);

            if (opp.StageName == 'Documents Requested' &&
                oldOpp.StageName != 'Documents Requested') {

                OpportunityTriggerHandler.handleDocumentsRequestedStage(
                    Trigger.new,
                    Trigger.oldMap
                );
                break;
            }

            if (opp.StageName == 'Closed Won' &&
                oldOpp.StageName != 'Closed Won') {

				OpportunityZohoSalesOrderHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
                break;
            }
        }
    }
    
    
    
}