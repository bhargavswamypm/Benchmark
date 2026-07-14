/**
 * @description
 * REST API endpoint to create Lead records in Salesforce.
 * Receives Lead details in JSON format from external systems
 * (Example: Google Form, Website Form) and creates a Lead record.
 *
 * @author Bhargav 
 */
@RestResource(urlMapping='/v1/leads/create')
global class LeadCreationEndpoint {
    
    @HttpPost
    global static void createLead() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        
        try {
            // Parse JSON body
            Map<String, Object> requestBody = (Map<String, Object>) JSON.deserializeUntyped(req.requestBody.toString());
            
            // Create Lead object
            Lead newLead = new Lead();
            
            // Map fields from request
            if (requestBody.containsKey('Name')) {
                newLead.LastName = (String) requestBody.get('Name');
            }
            if (requestBody.containsKey('Email')) {
                newLead.Email = (String) requestBody.get('Email');
            }
            if (requestBody.containsKey('Phone')) {
                newLead.Phone = (String) requestBody.get('Phone');
            }
            if (requestBody.containsKey('Company')) {
                newLead.Company = (String) requestBody.get('Company');
            }
            if (requestBody.containsKey('Title')) {
                newLead.Title = (String) requestBody.get('Title');
            }
            if (requestBody.containsKey('Country')) {
                newLead.Country = (String) requestBody.get('Country');
            }
            if (requestBody.containsKey('Description')) {
                newLead.Description = (String) requestBody.get('Description');
            }
            if (requestBody.containsKey('Industry')) {
                newLead.Industry = (String) requestBody.get('Industry');
            }
            
            // Set lead source to track origin
            newLead.LeadSource = 'Google Form';
            
            // Ensure required fields
            if (String.isBlank(newLead.LastName)) {
                newLead.LastName = newLead.FirstName != null ? newLead.FirstName : 'Lead';
            }
            
            // Insert lead
            insert newLead;
            
            // Success response
            res.statusCode = 201;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
                'success' => true,
                'message' => 'Lead created successfully',
                'leadId' => newLead.Id
            }));
            
        } catch (DmlException dmlEx) {
            // Handle DML errors (validation rules, required fields, etc.)
            res.statusCode = 400;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
                'success' => false,
                'error' => 'DML Exception',
                'message' => dmlEx.getMessage(),
                'numErrors' => dmlEx.getNumDml(),
                'errors' => getDmlErrors(dmlEx)
            }));
            
        } catch (JSONException jsonEx) {
            // Handle JSON parsing errors
            res.statusCode = 400;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
                'success' => false,
                'error' => 'Invalid JSON',
                'message' => jsonEx.getMessage()
            }));
            
        } catch (Exception ex) {
            // Handle unexpected errors
            res.statusCode = 500;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
                'success' => false,
                'error' => 'Server Error',
                'message' => ex.getMessage()
            }));
        }
    }
    
    /**
     * Extract DML errors from exception
     */
    private static List<Map<String, String>> getDmlErrors(DmlException dmlEx) {
        List<Map<String, String>> errors = new List<Map<String, String>>();
        for (Integer i = 0; i < dmlEx.getNumDml(); i++) {
            List<String> fieldNames = new List<String>(dmlEx.getDmlFieldNames(i));
            errors.add(new Map<String, String>{
                'statusCode' => String.valueOf(dmlEx.getDmlStatusCode(i)),
                'message' => dmlEx.getDmlMessage(i),
                'fields' => String.join(fieldNames, ',')
            });
        }
        return errors;
    }
}