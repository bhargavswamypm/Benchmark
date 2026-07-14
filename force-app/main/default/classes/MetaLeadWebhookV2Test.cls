@IsTest
private class MetaLeadWebhookV2Test {

/*
 * Mock response for Facebook Lead API callout
 */
private class FacebookLeadMock implements HttpCalloutMock {

    public HTTPResponse respond(HTTPRequest req) {

        HttpResponse res = new HttpResponse();
        res.setStatusCode(200);

        String responseBody =
        '{' +
            '"field_data":[' +
                '{"name":"full_name","values":["Rahul Kumar"]},' +
                '{"name":"email","values":["rahul@test.com"]},' +
                '{"name":"phone_number","values":["9876543210"]},' +
                '{"name":"company_name","values":["ZuziTech"]}' +
            ']' +
        '}';

        res.setBody(responseBody);
        return res;
    }
}

@IsTest
static void testVerifySuccess() {

    RestRequest req = new RestRequest();
    RestResponse res = new RestResponse();

    req.requestURI = '/services/apexrest/metaLeadWebhook/';
    req.httpMethod = 'GET';
    req.addParameter('hub.mode', 'subscribe');
    req.addParameter('hub.verify_token', 'MySecureToken123');
    req.addParameter('hub.challenge', '12345');

    RestContext.request = req;
    RestContext.response = res;

    Test.startTest();
    MetaLeadWebhookV2.verify();
    Test.stopTest();

    System.assertEquals(200, RestContext.response.statusCode);
    System.assertEquals(
        '12345',
        RestContext.response.responseBody.toString()
    );
}

@IsTest
static void testVerifyFailure() {

    RestRequest req = new RestRequest();
    RestResponse res = new RestResponse();

    req.requestURI = '/services/apexrest/metaLeadWebhook/';
    req.httpMethod = 'GET';
    req.addParameter('hub.mode', 'subscribe');
    req.addParameter('hub.verify_token', 'WrongToken');
    req.addParameter('hub.challenge', '12345');

    RestContext.request = req;
    RestContext.response = res;

    Test.startTest();
    MetaLeadWebhookV2.verify();
    Test.stopTest();

    System.assertEquals(403, RestContext.response.statusCode);
}

@IsTest
static void testReceiveLeadWebhook() {

    Test.setMock(
        HttpCalloutMock.class,
        new FacebookLeadMock()
    );

    String requestBody =
    '{' +
        '"entry":[' +
            '{' +
                '"changes":[' +
                    '{' +
                        '"value":{' +
                            '"leadgen_id":"123456789"' +
                        '}' +
                    '}' +
                ']' +
            '}' +
        ']' +
    '}';

    RestRequest req = new RestRequest();
    RestResponse res = new RestResponse();

    req.requestURI = '/services/apexrest/metaLeadWebhook/';
    req.httpMethod = 'POST';
    req.requestBody = Blob.valueOf(requestBody);

    RestContext.request = req;
    RestContext.response = res;

    Test.startTest();
    MetaLeadWebhookV2.receive();
    Test.stopTest();

    Lead l = [
        SELECT Id,
               LastName,
               Email,
               Phone,
               Company,
               LeadSource,
               Rating
        FROM Lead
        WHERE Email = 'rahul@test.com'
        LIMIT 1
    ];

    System.assertEquals('Rahul Kumar', l.LastName);
    System.assertEquals('rahul@test.com', l.Email);
    System.assertEquals('9876543210', l.Phone);
    System.assertEquals('ZuziTech', l.Company);
    System.assertEquals('Facebook', l.LeadSource);
    System.assertEquals('Hot', l.Rating);

    System.assertEquals(
        200,
        RestContext.response.statusCode
    );
}


}