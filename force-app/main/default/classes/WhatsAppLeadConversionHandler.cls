/**
 * Author: Bhargav
 * Purpose: Handler class that updates WhatsApp message records after Lead conversion.
 * Transfers the WhatsApp message relationship from the converted Lead to the newly created Contact.
 */
public class WhatsAppLeadConversionHandler {

    public static void handle(
        List<Lead> leads
    ) {

        Map<Id, Lead> leadMap =
            new Map<Id, Lead>(leads);

        List<WhatsApp_Message__c> msgs = [

            SELECT Id,
                   Lead__c,
                   Contact__c
            FROM WhatsApp_Message__c
            WHERE Lead__c IN :leadMap.keySet()
        ];

        for (WhatsApp_Message__c msg : msgs) {

            Lead l =
                leadMap.get(msg.Lead__c);

            msg.Contact__c =
                l.ConvertedContactId;
        }

        update msgs;
    }
}