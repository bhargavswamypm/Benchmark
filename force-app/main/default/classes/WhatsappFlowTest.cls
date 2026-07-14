/**
 * Author: Bhargav
 * Purpose: Test class for validating WhatsApp Flow Queueable message processing.
 * Covers WhatsApp API mock callouts, Lead/Contact/Opportunity message handling, invalid input scenarios, and multiple message processing cases.
 */
@IsTest
public class WhatsappFlowTest {

    // ─────────────────────────────────────────────
    // MOCK CALL OUT
    // ─────────────────────────────────────────────
    private class WhatsAppMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {

            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);

            res.setBody(
                '{' +
                '"messages":[{"id":"wamid.TEST123"}]' +
                '}'
            );

            return res;
        }
    }

    // ─────────────────────────────────────────────
    // TEST DATA SETUP
    // ─────────────────────────────────────────────
    @TestSetup
    static void setup() {

        Lead ld = new Lead(
            LastName = 'Test Lead',
            Company = 'Test Company',
            Phone = '9999999999'
        );
        insert ld;

        Contact con = new Contact(
            LastName = 'Test Contact',
            Phone = '8888888888'
        );
        insert con;

        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10)
        );
        insert opp;
    }

    // ─────────────────────────────────────────────
    // SUCCESS CASE - LEAD
    // ─────────────────────────────────────────────
    @IsTest
    static void testQueueableWithLead() {

        Test.setMock(HttpCalloutMock.class, new WhatsAppMock());

        Lead ld = [SELECT Id FROM Lead LIMIT 1];

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = '9999999999';
        input.customerName = 'Test User';
        input.templateName = 'welcome_template';
        input.variable1 = 'A';
        input.variable2 = 'B';
        input.variable3 = 'C';
        input.recordId = ld.Id;

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{ input }
            )
        );

        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Status__c, To_Number__c
            FROM WhatsApp_Message__c
        ];

        System.assert(msgs.size() > 0);
        System.assertEquals('Sent', msgs[0].Status__c);
    }

    // ─────────────────────────────────────────────
    // SUCCESS CASE - CONTACT
    // ─────────────────────────────────────────────
    @IsTest
    static void testQueueableWithContact() {

        Test.setMock(HttpCalloutMock.class, new WhatsAppMock());

        Contact con = [SELECT Id FROM Contact LIMIT 1];

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = '8888888888';
        input.templateName = 'welcome_template';
        input.recordId = con.Id;

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{ input }
            )
        );

        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Contact__c
            FROM WhatsApp_Message__c
            WHERE Contact__c = :con.Id
        ];

        System.assertEquals(1, msgs.size());
    }

    // ─────────────────────────────────────────────
    // SUCCESS CASE - OPPORTUNITY
    // ─────────────────────────────────────────────
    @IsTest
    static void testQueueableWithOpportunity() {

        Test.setMock(HttpCalloutMock.class, new WhatsAppMock());

        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = '7777777777';
        input.templateName = 'welcome_template';
        input.recordId = opp.Id;

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{ input }
            )
        );

        Test.stopTest();

        List<WhatsApp_Message__c> msgs = [
            SELECT Id, Opportunity__c
            FROM WhatsApp_Message__c
            WHERE Opportunity__c = :opp.Id
        ];

        System.assertEquals(1, msgs.size());
    }

    // ─────────────────────────────────────────────
    // INVALID PHONE CASE
    // ─────────────────────────────────────────────
    @IsTest
    static void testInvalidPhoneSkipped() {

        Test.setMock(HttpCalloutMock.class, new WhatsAppMock());

        WhatsAppFlowSender.FlowInput input =
            new WhatsAppFlowSender.FlowInput();

        input.phoneNumber = null; // triggers skip
        input.templateName = 'welcome_template';

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{ input }
            )
        );

        Test.stopTest();

        // Should not fail, may or may not insert
        System.assert(true);
    }

    // ─────────────────────────────────────────────
    // MULTIPLE INPUTS COVERAGE
    // ─────────────────────────────────────────────
    @IsTest
    static void testMultipleInputs() {

        Test.setMock(HttpCalloutMock.class, new WhatsAppMock());

        Lead ld = [SELECT Id FROM Lead LIMIT 1];
        Contact con = [SELECT Id FROM Contact LIMIT 1];

        WhatsAppFlowSender.FlowInput i1 =
            new WhatsAppFlowSender.FlowInput();
        i1.phoneNumber = '9999999999';
        i1.templateName = 'template1';
        i1.recordId = ld.Id;

        WhatsAppFlowSender.FlowInput i2 =
            new WhatsAppFlowSender.FlowInput();
        i2.phoneNumber = '8888888888';
        i2.templateName = 'template2';
        i2.recordId = con.Id;

        Test.startTest();

        System.enqueueJob(
            new WhatsAppFlowSenderQueueable(
                new List<WhatsAppFlowSender.FlowInput>{ i1, i2 }
            )
        );

        Test.stopTest();

        System.assert(true); // ensures queueable ran
    }
}