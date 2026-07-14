/**
 * Author: Bhargav
 * Purpose: Service class that processes Meta Lead webhook data and creates Salesforce Leads.
 * Retrieves lead details from Meta Graph API using the lead generation Id, maps the received
 * field data to Lead fields, and inserts the new Lead record into Salesforce.
 */
public with sharing class MetaLeadService {

    public static void process(Map<String,Object> change){

        Map<String,Object> value =
            (Map<String,Object>)change.get('value');

        if(value == null) return;

        String leadgenId =
            String.valueOf(value.get('leadgen_id'));

        if(String.isBlank(leadgenId)){
            return;
        }

        HttpRequest req = new HttpRequest();

        req.setEndpoint(
            'callout:Meta_Graph_API/' + leadgenId
        );

        req.setMethod('GET');

        HttpResponse res =
            new Http().send(req);

        if(res.getStatusCode() != 200){
            return;
        }

        Map<String,Object> leadData =
            (Map<String,Object>)
            JSON.deserializeUntyped(res.getBody());
        
        String platform = (String)leadData.get('platform');

		System.debug('Platform = ' + platform);

        List<Object> fieldData =
            (List<Object>)leadData.get('field_data');

        Lead l = new Lead();
        
        if(String.isNotBlank(platform)){

    platform = platform.toLowerCase();

    if(platform.contains('ig') ||
       platform.contains('instagram')){

        l.LeadSource = 'Instagram';

    }else if(platform.contains('fb') ||
             platform.contains('facebook')){

        l.LeadSource = 'Facebook';

    }else{

        l.LeadSource = 'Facebook';

    }

}else{

    l.LeadSource = 'Facebook';

}

        l.Company='Unknown';
        l.Rating='Hot';

        for(Object obj : fieldData){

            Map<String,Object> field =
                (Map<String,Object>)obj;

            String name =
                String.valueOf(field.get('name'));

            List<Object> values =
                (List<Object>)field.get('values');

            if(values == null || values.isEmpty()){
                continue;
            }

            String val =
                String.valueOf(values[0]);

            if(name=='full_name'){

                l.LastName = val;

            }else if(name=='email'){

                l.Email = val;

            }else if(name=='phone_number'){

                l.Phone = val;

            }else if(name=='company_name'){

                l.Company = val;

            }

        }

        insert l;

    }

}