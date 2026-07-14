/**
  * Author: Bhargav
  * Purpose: Apex service class that manages the user's active WhatsApp chat window.
  * Creates and maintains the currently selected chat record for Lead, Contact, or Opportunity,
  * and clears the active chat session when required.
  */
public with sharing class WhatsAppChatService {

    @AuraEnabled
    public static void setActiveChat(Id recordId) {

        Id userId = UserInfo.getUserId();

        List<Active_Chat_Window__c> existing = [
            SELECT Id
            FROM Active_Chat_Window__c
            WHERE User__c = :userId
        ];

        if(!existing.isEmpty()){
            delete existing;
        }

        Active_Chat_Window__c active = new Active_Chat_Window__c();

        active.User__c = userId;
        active.Active__c = true;

        Schema.SObjectType type = recordId.getSObjectType();

        if(type == Contact.SObjectType){

            active.Contact__c = recordId;

        }else if(type == Lead.SObjectType){

            active.Lead__c = recordId;

        }else if(type == Opportunity.SObjectType){

            List<OpportunityContactRole> roles = [
                SELECT Id, ContactId
                FROM OpportunityContactRole
                WHERE OpportunityId = :recordId
                ORDER BY IsPrimary DESC
                LIMIT 1
            ];

            if(!roles.isEmpty()){

                //active.Contact_Role__c = roles[0].Id;
                active.Contact__c = roles[0].ContactId;

            }

        }

        insert active;
    }

    @AuraEnabled
    public static void clearActiveChat(){

        delete [
            SELECT Id
            FROM Active_Chat_Window__c
            WHERE User__c = :UserInfo.getUserId()
        ];

    }

}