@IsTest
private class WhatsAppCampaignControllerTest {

    @TestSetup
    static void createData() {

        Campaign camp = new Campaign(
            Name = 'WhatsApp Test Campaign',
            IsActive = true
        );
        insert camp;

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

        CampaignMember cm1 = new CampaignMember(
            CampaignId = camp.Id,
            LeadId = ld.Id,
            Status = 'Yet to be Sent'
        );

        CampaignMember cm2 = new CampaignMember(
            CampaignId = camp.Id,
            ContactId = con.Id,
            Status = 'Yet to be Sent'
        );

        insert new List<CampaignMember>{cm1, cm2};
    }

    @IsTest
    static void testLaunchCampaignSuccess() {

        Campaign camp = [
            SELECT Id
            FROM Campaign
            LIMIT 1
        ];

        WhatsAppCampaignController.CampaignInput input =
            new WhatsAppCampaignController.CampaignInput();

        input.campaignId = camp.Id;
        input.templateName = 'welcome_template';
        input.variable = true;
        input.variable2 = 'Test2';
        input.variable3 = 'Test3';

        Test.startTest();

        List<WhatsAppCampaignController.CampaignOutput> result =
            WhatsAppCampaignController.launchCampaign(
                new List<WhatsAppCampaignController.CampaignInput>{
                    input
                }
            );

        Test.stopTest();

        System.assertEquals(1, result.size());

        System.assertEquals(
            2,
            result[0].recipientCount
        );

        System.assert(
            result[0].successMessage.contains('Campaign launched')
        );
    }

    @IsTest
    static void testLaunchCampaignNoRecipients() {

        Campaign emptyCamp = new Campaign(
            Name = 'Empty Campaign',
            IsActive = true
        );
        insert emptyCamp;

        WhatsAppCampaignController.CampaignInput input =
            new WhatsAppCampaignController.CampaignInput();

        input.campaignId = emptyCamp.Id;
        input.templateName = 'welcome_template';

        Test.startTest();

        List<WhatsAppCampaignController.CampaignOutput> result =
            WhatsAppCampaignController.launchCampaign(
                new List<WhatsAppCampaignController.CampaignInput>{
                    input
                }
            );

        Test.stopTest();

        System.assertEquals(1, result.size());

        System.assertEquals(
            'No members with "Yet to be Sent" status found.',
            result[0].errorMessage
        );
    }

    @IsTest
    static void testGetRecipientCount() {

        Campaign camp = [
            SELECT Id
            FROM Campaign
            LIMIT 1
        ];

        Test.startTest();

        Integer count =
            WhatsAppCampaignController.getRecipientCount(
                camp.Id
            );

        Test.stopTest();

        System.assertEquals(
            2,
            count
        );
    }

    @IsTest
    static void testSendCampaignMessageSuccess() {

        Campaign camp = [
            SELECT Id
            FROM Campaign
            LIMIT 1
        ];

        Test.startTest();

        String result =
            WhatsAppCampaignController.sendCampaignMessage(
                camp.Id,
                'welcome_template'
            );

        Test.stopTest();

        System.assert(
            result.startsWith('SUCCESS')
        );

        System.assert(
            result.contains('2 recipient')
        );
    }

    @IsTest
    static void testSendCampaignMessageNoRecipients() {

        Campaign emptyCamp = new Campaign(
            Name = 'No Recipient Campaign',
            IsActive = true
        );
        insert emptyCamp;

        Test.startTest();

        String result =
            WhatsAppCampaignController.sendCampaignMessage(
                emptyCamp.Id,
                'welcome_template'
            );

        Test.stopTest();

        System.assert(
            result.startsWith('ERROR')
        );

        System.assert(
            result.contains('No members')
        );
    }
}