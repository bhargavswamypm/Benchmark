/**
 * Author: Bhargav
 * Purpose: Queueable Apex class that processes Meta Lead webhook events asynchronously.
 * Parses incoming Meta payloads, identifies lead generation events, and passes lead data to the lead processing service.
 */
public with sharing class MetaLeadProcessor
implements Queueable, Database.AllowsCallouts {

    private String requestBody;

    public MetaLeadProcessor(String body){
        requestBody = body;
    }

    public void execute(QueueableContext qc){

        Map<String,Object> payload =
            (Map<String,Object>)JSON.deserializeUntyped(requestBody);

        List<Object> entries =
            (List<Object>)payload.get('entry');

        if(entries == null) return;

        for(Object entryObj : entries){

            Map<String,Object> entry =
                (Map<String,Object>)entryObj;

            List<Object> changes =
                (List<Object>)entry.get('changes');

            if(changes == null) continue;

            for(Object changeObj : changes){

                Map<String,Object> change =
                    (Map<String,Object>)changeObj;

                String field =
                    String.valueOf(change.get('field'));

                if(field != 'leadgen'){
                    continue;
                }

                MetaLeadService.process(change);

            }

        }

    }

}