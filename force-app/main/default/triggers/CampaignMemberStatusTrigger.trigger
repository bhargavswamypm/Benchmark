trigger CampaignMemberStatusTrigger on Campaign (after insert) {

    if(Trigger.isafter && Trigger.isinsert)
    {
        List <CampaignMemberStatus> cmsList = new List<CampaignMemberStatus>{};
        for(Campaign camp : Trigger.New){
            CampaignMemberStatus cm = new CampaignMemberStatus();
            cm.CampaignId = camp.id;
            cm.label='Yet To be Sent';
            cm.IsDefault= True;
            cmsList.add(cm);
      
        }
        insert cmsList;
        
    }
}