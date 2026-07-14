/**
 * Author      : Bhargav
 * Description : Controller for Experience Cloud/Site password management.
 * Allows authenticated users to change their password by validating
 * the current password and updating it with a new password.
 */
public with sharing class ChangePasswordController {
    public String oldPassword {get; set;}
    public String newPassword {get; set;}
    public String verifyNewPassword {get; set;}        
    
    public PageReference changePassword() {
        return Site.changePassword(newPassword, verifyNewPassword, oldpassword);    
    }     
    
   	public ChangePasswordController() {}
}