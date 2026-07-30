public class GenerateInvoices {
    
    @InvocableMethod
    public static List<boolean> createInvoices(List<ID> recId){
        
        List<Invoice__c> invoiceDeleteList = new List<Invoice__c>();
        List<Invoice__c> invoiceCreateList = new List<Invoice__c>();
        
        Opportunity opp = [SELECT Id, 
                           Name,
                           AccountId,
                           Contract_Type__c,
                           Payment_Term__c,
                           Estimated_Amount__c,
                           Estimated_Margin__c, 
                           Percentage_No_1__c,
                           First_Schedule_Due_Date__c,
                           Percentage_No_2__c,
                           Second_Schedule_Due_Date__c,
                           Percentage_No_3__c,
                           Third_Schedule_Due_Date__c,
                           Percentage_No_4__c,
                           Fourth_Schedule_Due_Date__c,
                           Percentage_No_5__c,
                           Fifth_Schedule_Due_Date__c,
                           StageName,
                           Probability,
                           Client_Name__c,
                         //  Of_Revisions__c,
                           LeadSource 
                           FROM Opportunity 
                           WHERE Id IN :recId];
        
        
        if(opp!=null){
            if(opp.AccountId!=Null &&
               opp.Estimated_Amount__c!=Null &&
               opp.Estimated_Margin__c!=Null &&
               opp.Contract_Type__c!=Null &&
               opp.Payment_Term__c!=Null &&
            //   opp.Of_Revisions__c!=Null &&
            //   opp.Client_Name__c!=Null &&
            //   opp.LeadSource!=Null &&
               //opp.StageName=='Awarded' ||
				opp.Probability >= 75
              ){
                  List<Invoice__c> invoiceList = [Select Name, Invoice_Date__c, Opportunity__c, Account__c from Invoice__c where Opportunity__r.Id IN :recId];
                  Integer paymentTerms = Integer.valueOf(opp.Payment_Term__c);
                  if(opp.Contract_Type__c == 'Percentage'){
                      for(Integer i = 0 ; i < paymentTerms ; i++) {
                          Invoice__c invObj = new Invoice__c();
                          invObj.Invoice_Status__c = 'Draft';
                          invObj.Opportunity__c = opp.Id;
                          invObj.account__c = opp.AccountId;
                          invObj.Invoice_Date__c =  System.today();
                          
                          if(i==0 && opp.Percentage_No_1__c!= 0){
                              invObj.Invoice_Amount__c = (opp.Percentage_No_1__c * opp.Estimated_Amount__c)/100;
                              invObj.Due_Date__c = opp.First_Schedule_Due_Date__c;
                          }
                          else if(i==1 && opp.Percentage_No_2__c!= 0){
                              invObj.Invoice_Amount__c = (opp.Percentage_No_2__c * opp.Estimated_Amount__c)/100;
                              invObj.Due_Date__c = opp.Second_Schedule_Due_Date__c;
                          }
                          else if(i==2 && opp.Percentage_No_3__c!= 0){
                              invObj.Invoice_Amount__c = (opp.Percentage_No_3__c * opp.Estimated_Amount__c)/100;
                              invObj.Due_Date__c = opp.Third_Schedule_Due_Date__c;
                          }
                          else if(i==3 && opp.Percentage_No_4__c!= 0){
                              invObj.Invoice_Amount__c = (opp.Percentage_No_4__c * opp.Estimated_Amount__c)/100;
                              invObj.Due_Date__c = opp.Fourth_Schedule_Due_Date__c;
                          }
                          else if(i==4 && opp.Percentage_No_5__c!= 0){
                              invObj.Invoice_Amount__c = (opp.Percentage_No_5__c * opp.Estimated_Amount__c)/100;
                              invObj.Due_Date__c = opp.Fifth_Schedule_Due_Date__c;
                          }
                          else{
                              
                          }
                          invoiceCreateList.add(invObj);
                      }
                  }else{
                      for(Integer i = 0 ; i < paymentTerms ; i++) {
                          Invoice__c invObj = new Invoice__c();
                          invObj.Invoice_Status__c = 'Draft';
                          invObj.Opportunity__c = opp.Id;
                          invObj.account__c = opp.AccountId;
                          invObj.Invoice_Amount__c = (opp.Estimated_Amount__c /paymentTerms);
                          InvObj.Invoice_Date__c = System.today();
                          
                          invoiceCreateList.add(invObj);
                      }
                  }
                  if(!invoiceList.isEmpty()) {
                      delete invoiceList;
                  }
                  
                  if(!invoiceCreateList.isEmpty()) {
                      insert invoiceCreateList;
                  }
                  
                  
              }
        }
        
        List<boolean> bList=new  List<boolean>(); 
        if(invoiceCreateList!=null){
            bList.add(true);
        }
        
        return bList;
        
    }
    
}