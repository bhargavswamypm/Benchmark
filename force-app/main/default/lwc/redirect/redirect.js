import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
 
export default class RedirectToChecklist extends NavigationMixin(LightningElement) {
 
_recordId;
    @api
    set recordId(value) {
        this._recordId = value;
        console.log('Record Id:', value);
        if (value) {
            this.redirectToAppPage();
        }
    }
    get recordId() {
        return this._recordId;
    }
    redirectToAppPage() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: {
                apiName: 'Define_CheckList'
            },
            state: {
                c__productId: this.recordId
            }
        });
        //this.dispatchEvent(new CloseActionScreenEvent());
    }
}