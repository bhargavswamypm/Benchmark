import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import runConversion from '@salesforce/apex/LeadConvertLwcController.runConversion';

export default class LeadConvertRedirect extends NavigationMixin(LightningElement) {
    @api recordId;

    @api
    invoke() {
        this.convertAndRedirect();
    }

    async convertAndRedirect() {
        try {
            const result = await runConversion({ leadId: this.recordId });
            if (result.opportunityId) {
                this[NavigationMixin.Navigate]({
                    type: 'standard__recordPage',
                    attributes: {
                        recordId: result.opportunityId,
                        objectApiName: 'Opportunity',
                        actionName: 'view'
                    }
                });
            } else {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Conversion Failed',
                    message: result.errorMessage || 'Unable to convert lead.',
                    variant: 'error'
                }));
            }
        } catch (e) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: e.body ? e.body.message : e.message,
                variant: 'error'
            }));
        }
    }
}