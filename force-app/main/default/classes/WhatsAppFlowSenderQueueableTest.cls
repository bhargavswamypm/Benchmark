@IsTest
private class WhatsAppFlowSenderQueueableTest {

    /*
     * Mock Success Response
     */
    private class SuccessMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {

            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody(
                '{"messaging_product":"whatsapp",' +
                '"contacts":[{"input":"+919999999999","wa_id":"919999999999"}],' +
                '"messages":[{"id":"wamid.TEST123456"}]}'
            );
            return res;
        }
    }

    /*
     * Mock Failed Response
     */
    private class FailureMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {

            HttpResponse res = new HttpResponse();
            res.setStatusCode(400);
            res.setBody(
                '{"error":{"message":"Bad Request"}}'
            );
            return res;
        }
    }

    @TestSetup
    static void setupData() {

        Lead ld = new Lead(
            LastName = 'Test Lead',
            Company = 'Test Company',
            Phone = '9999999999'
        );
        insert ld;

        Contact con = new Contact(
            LastName = 'Test Contact'
        );
        insert con;

        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
    }

    @IsTest
    static void testSuccessfulSend() {

        Test.setMock(
            HttpCalloutMock.class,
            new SuccessMock()
        );

        Lead ld = [
            SELECT Id
            FROM Lead
            LIMIT 1
        ];

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = '9999999999';
        input.customerName = 'John';
        input.variable1 = 'Booking';
        input.variable2 = 'Travel';
        input.variable3 = 'Confirmed';
        input.templateName = 'welcome_template';
        input.recordId = ld.Id;

        List<WhatsAppFlowSender.FlowInput> inputs =
            new List<WhatsAppFlowSender.FlowInput>{input};

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(inputs)
        );

        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id,
                   Status__c,
                   To_Number__c,
                   WhatsApp_Message_Id__c
            FROM WhatsApp_Message__c
        ];

        System.assertEquals(
            1,
            msgs.size()
        );

        System.assertEquals(
            'Sent',
            msgs[0].Status__c
        );

        System.assert(
            msgs[0].WhatsApp_Message_Id__c
            .contains('wamid')
        );
    }

    @IsTest
    static void testFailedSend() {

        Test.setMock(
            HttpCalloutMock.class,
            new FailureMock()
        );

        Contact con = [
            SELECT Id
            FROM Contact
            LIMIT 1
        ];

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = '8888888888';
        input.customerName = 'Failure User';
        input.templateName = 'welcome_template';
        input.recordId = con.Id;

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{input}
            )
        );

        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id,
                   Status__c
            FROM WhatsApp_Message__c
            ORDER BY CreatedDate DESC
        ];

        System.assertEquals(
            'Failed',
            msgs[0].Status__c
        );
    }

    @IsTest
    static void testInvalidPhone() {

        Test.setMock(
            HttpCalloutMock.class,
            new SuccessMock()
        );

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = '';
        input.templateName = 'welcome_template';

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{input}
            )
        );

        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id
            FROM WhatsApp_Message__c
        ];

        System.assertEquals(
            0,
            msgs.size()
        );
    }

    @IsTest
    static void testOpportunityLinking() {

        Test.setMock(
            HttpCalloutMock.class,
            new SuccessMock()
        );

        Opportunity opp = [
            SELECT Id
            FROM Opportunity
            LIMIT 1
        ];

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = '7777777777';
        input.templateName = 'welcome_template';
        input.recordId = opp.Id;

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{input}
            )
        );

        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id,
                   Opportunity__c
            FROM WhatsApp_Message__c
            WHERE Opportunity__c = :opp.Id
        ];

        System.assertEquals(
            1,
            msgs.size()
        );
    }
}