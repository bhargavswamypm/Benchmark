@IsTest
private class LeadCreationEndpointTest {

    @IsTest
    static void testCreateLeadSuccess() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        req.requestURI = '/services/apexrest/v1/leads/create';
        req.httpMethod = 'POST';

        Map<String,Object> payload = new Map<String,Object>{
            'Name'        => 'John Doe',
            'Email'       => 'john' + DateTime.now().getTime() + '@test.com',
            'Phone'       => '9876543210',
            'Company'     => 'OpenAI',
            'Title'       => 'Developer',
            'Country'     => 'India',
            //'Description' => 'Test Lead',
            'Industry'    => 'Technology',
            'LeadType'    => 'FIT'
        };

        req.requestBody = Blob.valueOf(JSON.serialize(payload));

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        LeadCreationEndpoint.createLead();
        Test.stopTest();

        System.assertEquals(
            201,
            RestContext.response.statusCode,
            RestContext.response.responseBody.toString()
        );

        Lead l = [
            SELECT Id, LastName, Email, Phone, Company
            FROM Lead
            WHERE Email = :((String)payload.get('Email'))
            LIMIT 1
        ];

        System.assertEquals('John Doe', l.LastName);
        System.assertEquals('OpenAI', l.Company);
    }

    @IsTest
    static void testCreateLeadInvalidJson() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        req.requestURI = '/services/apexrest/v1/leads/create';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf('{invalid json');

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        LeadCreationEndpoint.createLead();
        Test.stopTest();

        System.assertEquals(
            400,
            RestContext.response.statusCode
        );
    }

    @IsTest
    static void testCreateLeadDmlException() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        req.requestURI = '/services/apexrest/v1/leads/create';
        req.httpMethod = 'POST';

        Map<String,Object> payload = new Map<String,Object>{
            'Name'     => 'Bad Lead',
            'Email'    => 'bad' + DateTime.now().getTime() + '@test.com',
            'Phone'    => '9999999999'
            // Company missing intentionally
        };

        req.requestBody = Blob.valueOf(JSON.serialize(payload));

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        LeadCreationEndpoint.createLead();
        Test.stopTest();

        System.assertEquals(
            400,
            RestContext.response.statusCode
        );
    }

    @IsTest
    static void testCreateLeadWithoutName() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        req.requestURI = '/services/apexrest/v1/leads/create';
        req.httpMethod = 'POST';

        Map<String,Object> payload = new Map<String,Object>{
            'Email'    => 'noname' + DateTime.now().getTime() + '@test.com',
            'Phone'    => '8888888888',
            'Company'  => 'OpenAI',
            'LeadType' => 'MICE'
        };

        req.requestBody = Blob.valueOf(JSON.serialize(payload));

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        LeadCreationEndpoint.createLead();
        Test.stopTest();

        Lead l = [
            SELECT Id, LastName
            FROM Lead
            WHERE Email = :((String)payload.get('Email'))
            LIMIT 1
        ];

        System.assertEquals('Lead', l.LastName);
    }
}