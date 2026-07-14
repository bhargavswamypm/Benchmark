@isTest
public class CampaignMemberStatusTriggerTest {

    
    @testSetup 
    static void setup(){
        Campaign camp = new Campaign();
        camp.name = 'Test 100';
        camp.IsActive = true;
        insert camp;
        
    }
    
    @isTest
    static void AfterInsertion(){
        campaign camp = [Select id from campaign where name = 'Test 100'];
            CampaignMemberStatus cm = new CampaignMemberStatus();
            cm.CampaignId = camp.id;
            cm.label='Yet To be Sent 2';
            cm.IsDefault= True;
        	insert cm;
    }
    
}