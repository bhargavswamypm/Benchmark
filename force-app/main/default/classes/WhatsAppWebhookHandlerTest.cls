@isTest
private class WhatsAppWebhookHandlerTest {
    
    // Helper to set up REST context
    private static void setupRestContext(String method, String body, Map<String, String> params) {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        
        req.requestURI = '/services/apexrest/whatsapp/webhook/';
        req.httpMethod = method;
        
        if (body != null) {
            req.requestBody = Blob.valueOf(body);
        }
        
        if (params != null) {
            for (String key : params.keySet()) {
                req.addParameter(key, params.get(key));
            }
        }
        
        RestContext.request = req;
        RestContext.response = res;
    }
    
    // Test verify webhook - success
    @isTest
    static void testVerifyWebhook_Success() {
        // Get verify token from custom metadata
        WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');
        String verifyToken = cfg != null ? cfg.Verify_Token__c : 'testtoken123';
        
        Map<String, String> params = new Map<String, String>{
            'hub.mode'      => 'subscribe',
            'hub.verify_token' => verifyToken,
            'hub.challenge' => 'challenge_abc123'
        };
        
        setupRestContext('GET', null, params);
        
        Test.startTest();
        WhatsAppWebhookHandler.verifyWebhook();
        Test.stopTest();
        
        System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals('challenge_abc123', RestContext.response.responseBody.toString());
    }
    
    // Test verify webhook - wrong token
    @isTest
    static void testVerifyWebhook_WrongToken() {
        Map<String, String> params = new Map<String, String>{
            'hub.mode'         => 'subscribe',
            'hub.verify_token' => 'wrongtoken',
            'hub.challenge'    => 'challenge_abc123'
        };
        
        setupRestContext('GET', null, params);
        
        Test.startTest();
        WhatsAppWebhookHandler.verifyWebhook();
        Test.stopTest();
        
        System.assertEquals(403, RestContext.response.statusCode);
    }
    
    // Test verify webhook - wrong mode
    @isTest
    static void testVerifyWebhook_WrongMode() {
        WhatsApp_Config__mdt cfg = WhatsApp_Config__mdt.getInstance('Default');
        String verifyToken = cfg != null ? cfg.Verify_Token__c : 'testtoken123';
        
        Map<String, String> params = new Map<String, String>{
            'hub.mode'         => 'wrongmode',
            'hub.verify_token' => verifyToken,
            'hub.challenge'    => 'challenge_abc123'
        };
        
        setupRestContext('GET', null, params);
        
        Test.startTest();
        WhatsAppWebhookHandler.verifyWebhook();
        Test.stopTest();
        
        System.assertEquals(403, RestContext.response.statusCode);
    }
    
    // Test receive message - text message
    @isTest
    static void testReceiveMessage_TextMessage() {
        String payload = '{"object":"whatsapp_business_account","entry":[{"id":"1470309534318627","changes":[{"value":{"messaging_product":"whatsapp","metadata":{"display_phone_number":"15556459970","phone_number_id":"1151286028065426"},"contacts":[{"profile":{"name":"Test User"},"wa_id":"918050892374"}],"messages":[{"id":"wamid.test123","timestamp":"1704902988","from":"918050892374","type":"text","text":{"body":"Hello from test!"}}]},"field":"messages"}]}]}';
        
        setupRestContext('POST', payload, null);
        
        Test.startTest();
        WhatsAppWebhookHandler.receiveMessage();
        Test.stopTest();
        
        System.assertEquals(200, RestContext.response.statusCode);
    }
    
    // Test receive message - empty body
    @isTest
    static void testReceiveMessage_EmptyBody() {
        setupRestContext('POST', '{}', null);
        
        Test.startTest();
        WhatsAppWebhookHandler.receiveMessage();
        Test.stopTest();
        
        System.assertEquals(200, RestContext.response.statusCode);
    }
    
    // Test receive message - invalid JSON
    @isTest
    static void testReceiveMessage_InvalidJSON() {
        setupRestContext('POST', 'invalid json {{{{', null);
        
        Test.startTest();
        WhatsAppWebhookHandler.receiveMessage();
        Test.stopTest();
        
        // Should still return 200 - exception handled gracefully
        System.assertEquals(200, RestContext.response.statusCode);
    }
    
    // Test receive message - status update (no messages key)
    @isTest
    static void testReceiveMessage_StatusUpdate() {
        String payload = '{"object":"whatsapp_business_account","entry":[{"id":"1470309534318627","changes":[{"value":{"messaging_product":"whatsapp","statuses":[{"id":"wamid.test","status":"delivered","timestamp":"1704902988","recipient_id":"918050892374"}]},"field":"messages"}]}]}';
        
        setupRestContext('POST', payload, null);
        
        Test.startTest();
        WhatsAppWebhookHandler.receiveMessage();
        Test.stopTest();
        
        System.assertEquals(200, RestContext.response.statusCode);
    }
}