@IsTest
private class WhatsAppAttachmentSenderTest {

private class SuccessMock implements HttpCalloutMock {

    public HTTPResponse respond(HTTPRequest req) {

        HttpResponse res = new HttpResponse();

        res.setStatusCode(200);

        res.setBody(
            '{"messages":[{"id":"wamid.ATTACH123"}]}'
        );

        return res;
    }
}

/*
    FAILURE MOCK
*/
private class FailureMock implements HttpCalloutMock {

    public HTTPResponse respond(HTTPRequest req) {

        HttpResponse res = new HttpResponse();

        res.setStatusCode(500);

        res.setBody(
            '{"error":"Server Error"}'
        );

        return res;
    }
}

/*
    EXCEPTION MOCK
*/
private class ExceptionMock implements HttpCalloutMock {

    public HTTPResponse respond(HTTPRequest req) {

        throw new CalloutException(
            'Simulated Callout Exception'
        );
    }
}

@IsTest
static void testAttachmentSendSuccess() {

    WhatsApp_Message__c msg =
        new WhatsApp_Message__c(
            Name = 'Attachment Success',
            Message_Body__c = 'Test',
            Message_Type__c = 'Outbound',
            Status__c = 'Queued'
        );

    insert msg;

    Test.setMock(
        HttpCalloutMock.class,
        new SuccessMock()
    );

    Test.startTest();

    System.enqueueJob(
        new WhatsAppAttachmentSender(
            msg.Id,
            '919999999999',
            'Caption',
            'sample.pdf',
            'application/pdf',
            'document',
            'MEDIA123',
            '123456789'
        )
    );

    Test.stopTest();

    WhatsApp_Message__c updated = [

        SELECT Status__c,
               WhatsApp_Message_Id__c,
               WhatsApp_Response__c

        FROM WhatsApp_Message__c

        WHERE Id = :msg.Id
    ];

    System.assertEquals(
        'Sent',
        updated.Status__c
    );

    System.assertEquals(
        'wamid.ATTACH123',
        updated.WhatsApp_Message_Id__c
    );

    System.assert(
        updated.WhatsApp_Response__c.contains(
            'messages'
        )
    );
}

@IsTest
static void testAttachmentSendFailureResponse() {

    WhatsApp_Message__c msg =
        new WhatsApp_Message__c(
            Name = 'Attachment Failure',
            Message_Body__c = 'Test',
            Message_Type__c = 'Outbound',
            Status__c = 'Queued'
        );

    insert msg;

    Test.setMock(
        HttpCalloutMock.class,
        new FailureMock()
    );

    Test.startTest();

    System.enqueueJob(
        new WhatsAppAttachmentSender(
            msg.Id,
            '918888888888',
            'Caption',
            'image.jpg',
            'image/jpeg',
            'image',
            'MEDIA456',
            '123456789'
        )
    );

    Test.stopTest();

    WhatsApp_Message__c updated = [

        SELECT Status__c,
               WhatsApp_Response__c

        FROM WhatsApp_Message__c

        WHERE Id = :msg.Id
    ];

    System.assertEquals(
        'Failed',
        updated.Status__c
    );

    System.assert(
        updated.WhatsApp_Response__c.contains(
            'Server Error'
        )
    );
}

@IsTest
static void testAttachmentSendException() {

    WhatsApp_Message__c msg =
        new WhatsApp_Message__c(
            Name = 'Attachment Exception',
            Message_Body__c = 'Test',
            Message_Type__c = 'Outbound',
            Status__c = 'Queued'
        );

    insert msg;

    Test.setMock(
        HttpCalloutMock.class,
        new ExceptionMock()
    );

    Test.startTest();

    System.enqueueJob(
        new WhatsAppAttachmentSender(
            msg.Id,
            '917777777777',
            'Caption',
            'video.mp4',
            'video/mp4',
            'video',
            'MEDIA789',
            '123456789'
        )
    );

    Test.stopTest();

    WhatsApp_Message__c updated = [

        SELECT Status__c,
               Error_Message__c

        FROM WhatsApp_Message__c

        WHERE Id = :msg.Id
    ];

    System.assertEquals(
        'Failed',
        updated.Status__c
    );

    System.assert(
        updated.Error_Message__c.contains(
            'Simulated Callout Exception'
        )
    );
}

@IsTest
static void testSendAsyncMethod() {

    WhatsApp_Message__c msg =
        new WhatsApp_Message__c(
            Name = 'Async Attachment',
            Message_Body__c = 'Async',
            Message_Type__c = 'Outbound',
            Status__c = 'Queued'
        );

    insert msg;

    Test.setMock(
        HttpCalloutMock.class,
        new SuccessMock()
    );

    Test.startTest();

    WhatsAppAttachmentSender.sendAsync(
        msg.Id,
        '916666666666',
        'Async Caption',
        'async.pdf',
        'application/pdf',
        'document',
        'MEDIA999',
        '123456789'
    );

    Test.stopTest();

    WhatsApp_Message__c updated = [

        SELECT Status__c,
               WhatsApp_Message_Id__c

        FROM WhatsApp_Message__c

        WHERE Id = :msg.Id
    ];

    System.assertEquals(
        'Sent',
        updated.Status__c
    );

    System.assertEquals(
        'wamid.ATTACH123',
        updated.WhatsApp_Message_Id__c
    );
}

}