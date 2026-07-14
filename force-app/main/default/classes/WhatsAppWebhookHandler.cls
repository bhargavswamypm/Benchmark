/**
 * Author: Bhargav
 * Purpose: REST API webhook handler class that receives and validates external webhook requests from Meta platforms.
 * Handles WhatsApp message events, Meta lead events, and Threads events by routing payloads to respective asynchronous processors.
 */
@RestResource(urlMapping='/whatsapp/webhook/*')
global with sharing class WhatsAppWebhookHandler {

    @HttpGet
    global static void verifyWebhook() {
        RestRequest  req = RestContext.request;
        RestResponse res = RestContext.response;

        String mode      = req.params.get('hub.mode');
        String token     = req.params.get('hub.verify_token');
        String challenge = req.params.get('hub.challenge');

        WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');

        if (mode == 'subscribe' && token == cfg.Verify_Token__c) {
            res.statusCode   = 200;
            res.responseBody = Blob.valueOf(challenge);
        } else {
            res.statusCode = 403;
        }
    }

    @HttpPost
    global static void receive() {

        RestContext.response.statusCode = 200;

        String body =
            RestContext.request.requestBody.toString();

        Map<String,Object> payload =
            (Map<String,Object>)JSON.deserializeUntyped(body);

        String objectType =
            String.valueOf(payload.get('object'));

switch on objectType {

    when 'whatsapp_business_account' {

        System.enqueueJob(
            new WhatsAppMessageProcessor(body)
        );

    }

    when 'page' {

        System.enqueueJob(
            new MetaLeadProcessor(body)
        );

    }

    when 'threads' {

        System.enqueueJob(
            new ThreadsWebhookProcessor(body)
        );

    }

    when else {

        System.debug('Unknown webhook type');

    }

}

    }
    
    
}