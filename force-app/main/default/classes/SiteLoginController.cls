/**
 * Author      : Bhargav
 * Description : Controller for Experience Cloud/Site login functionality.
 * Authenticates users using username and password credentials and
 * redirects them to the requested page after successful login.
 */
global with sharing class SiteLoginController {
    global String username {get; set;}
    global String password {get; set;}

    global PageReference login() {
        String startUrl = System.currentPageReference().getParameters().get('startURL');
        return Site.login(username, password, startUrl);
    }
    
   	global SiteLoginController () {}
}