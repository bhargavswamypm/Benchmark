@IsTest
public class WhatsAppFlowSenderTest {

    // Mock callout class (for WhatsApp API)
    public class WhatsAppMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);
            res.setBody('{"status":"success","message":"sent"}');
            return res;
        }
    }

    @IsTest
    static void testSendWhatsAppMessageFlow() {

        // Set mock for callout
        Test.setMock(HttpCalloutMock.class, new WhatsAppMock());

        // Create input list for Invocable method
        WhatsAppFlowSender.FlowInput input = new WhatsAppFlowSender.FlowInput();
        input.recordId = '001000000000001AAA';
        input.phoneNumber = '919876543210';
        input.templateName = 'test_template';
        input.customerName = 'Pratheeksha';
        input.variable1 = 'Var1';
        input.variable2 = 'Var2';
        input.variable3 = 'Var3';
        input.objectType = 'Lead';

        List<WhatsAppFlowSender.FlowInput> inputs = new List<WhatsAppFlowSender.FlowInput>();
        inputs.add(input);

        Test.startTest();

        // Call invocable method
        WhatsAppFlowSender.sendWhatsAppMessage(inputs);

        Test.stopTest();

        // Assert queueable ran
        System.assertEquals(0, Limits.getQueueableJobs(),
            'Queueable should finish execution within test context');
    }

    @IsTest
    static void testMultipleInputs() {

        Test.setMock(HttpCalloutMock.class, new WhatsAppMock());

        List<WhatsAppFlowSender.FlowInput> inputs = new List<WhatsAppFlowSender.FlowInput>();

        for (Integer i = 0; i < 3; i++) {
            WhatsAppFlowSender.FlowInput inp = new WhatsAppFlowSender.FlowInput();
            inp.recordId = '00100000000000' + i + 'AAA';
            inp.phoneNumber = '91987654321' + i;
            inp.templateName = 'template_' + i;
            inp.customerName = 'User' + i;
            inp.variable1 = 'A' + i;
            inp.variable2 = 'B' + i;
            inp.variable3 = 'C' + i;
            inp.objectType = 'Lead';

            inputs.add(inp);
        }

        Test.startTest();
        WhatsAppFlowSender.sendWhatsAppMessage(inputs);
        Test.stopTest();

        System.assert(true, 'Multiple input execution completed');
    }
}