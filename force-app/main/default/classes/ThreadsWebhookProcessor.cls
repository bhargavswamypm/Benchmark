/**
  * Author: Bhargav
  * Purpose: Queueable Apex class that asynchronously processes Threads webhook events.
  * Parses incoming webhook payloads, extracts change events, and passes each event
  * to the Threads service class for further processing.
  */
public with sharing class ThreadsWebhookProcessor
implements Queueable {

    private String requestBody;

    public ThreadsWebhookProcessor(String body){

        requestBody = body;

    }

    public void execute(QueueableContext qc){

        Map<String,Object> payload =
            (Map<String,Object>)JSON.deserializeUntyped(requestBody);

        List<Object> entries =
            (List<Object>)payload.get('entry');

        if(entries == null){
            return;
        }

        for(Object entryObj : entries){

            Map<String,Object> entry =
                (Map<String,Object>)entryObj;

            List<Object> changes =
                (List<Object>)entry.get('changes');

            if(changes == null){
                continue;
            }

            for(Object changeObj : changes){

                Map<String,Object> change =
                    (Map<String,Object>)changeObj;

                ThreadsService.process(change);

            }

        }

    }

}