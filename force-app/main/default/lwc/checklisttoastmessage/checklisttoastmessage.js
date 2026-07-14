import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { FlowNavigationFinishEvent } from 'lightning/flowSupport';

export default class ToastMessage extends LightningElement {

    @api title = 'Success';
    @api message = 'Done!';
    @api variant = 'success';

    hasShownToast = false;

    renderedCallback() {

        if (this.hasShownToast) {
            return;
        }

        this.hasShownToast = true;

        this.dispatchEvent(
            new ShowToastEvent({
                title: this.title,
                message: this.message,
                variant: this.variant,
                mode: 'dismissable'
            })
        );

        // Auto-finish flow after 1 second
        window.setTimeout(() => {
            this.dispatchEvent(
                new FlowNavigationFinishEvent()
            );
        }, 10);
    }
}