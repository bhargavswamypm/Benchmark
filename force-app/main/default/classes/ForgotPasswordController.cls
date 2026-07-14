/**
 * Author      : Bhargav
 * Description : Controller for Experience Cloud/Site forgot password functionality.
 * Allows users to request a password reset link by submitting their username
 * and redirects them to the password reset confirmation page.
 */
public with sharing class ForgotPasswordController {
    public String username {get; set;}   
       
    public ForgotPasswordController() {}
	
  	public PageReference forgotPassword() {
  		boolean success = Site.forgotPassword(username);
  		PageReference pr = Page.ForgotPasswordConfirm;
  		pr.setRedirect(true);
  		
  		if (success) {  			
  			return pr;
  		}
  		return null;
  	}
}