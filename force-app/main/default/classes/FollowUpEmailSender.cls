/**
 * Author      : Bhargav
 * Description : Sends consolidated follow-up reminder emails to Lead owners.
 * Groups leads by owner and sends a single email containing all scheduled
 * follow-up leads assigned to that user.
 */
public class FollowUpEmailSender {

    @InvocableMethod(label='Send Consolidated Follow Up Emails')
    public static void sendEmails(List<List<Lead>> leadLists) {
        List<Lead> leads = leadLists[0];

        // Group leads by OwnerId
        Map<Id, List<Lead>> leadsByOwner = new Map<Id, List<Lead>>();
        for (Lead l : leads) {
            if (!leadsByOwner.containsKey(l.OwnerId)) {
                leadsByOwner.put(l.OwnerId, new List<Lead>());
            }
            leadsByOwner.get(l.OwnerId).add(l);
        }

        // Fetch owner emails
        Map<Id, User> owners = new Map<Id, User>(
            [SELECT Id, Email, Name FROM User WHERE Id IN :leadsByOwner.keySet()]
        );

        // Build and send one email per owner
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();

        for (Id ownerId : leadsByOwner.keySet()) {
            List<Lead> ownerLeads = leadsByOwner.get(ownerId);
            User owner = owners.get(ownerId);

            if (owner == null || String.isBlank(owner.Email)) continue;

            // Build email body
            String body = 'Hi ' + owner.Name + ',\n\n';
            body += 'You have ' + ownerLeads.size() + ' follow-up(s) scheduled for tomorrow:\n\n';

            for (Lead l : ownerLeads) {
                body += '• ' + l.Name;
                if (String.isNotBlank(l.Company)) body += ' (' + l.Company + ')';
                if (String.isNotBlank(l.Phone)) body += ' — ' + l.Phone;
                body += '\n';
            }

            body += '\nPlease make sure to follow up on time.\n\nThanks,\nSalesforce CRM';

            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(new List<String>{ owner.Email });
            mail.setSubject('Tomorrow\'s Follow-Up Leads — ' + ownerLeads.size() + ' Lead(s)');
            mail.setPlainTextBody(body);
            mail.setSaveAsActivity(false);

            emails.add(mail);
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }
}