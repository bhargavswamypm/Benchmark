trigger LeadTrigger on Lead (after update) {

    List<Lead> converted =
        new List<Lead>();

    for (Lead l : Trigger.new) {

        Lead oldLead =
            Trigger.oldMap.get(l.Id);

        if (
            !oldLead.IsConverted &&
            l.IsConverted
        ) {
            converted.add(l);
        }
    }

    if (!converted.isEmpty()) {

        WhatsAppLeadConversionHandler.handle(converted);
    }
}