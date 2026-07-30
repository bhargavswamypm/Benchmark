import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

import getQuoteDocument
    from '@salesforce/apex/OpportunityQuoteDocumentController.getQuoteDocument';

export default class ApprovalQuoteViewer extends NavigationMixin(LightningElement) {

    @api recordId;

    quoteDoc;
    isLoading = true;

    connectedCallback() {
        this.loadFile();
    }

    async loadFile() {
        try {
            this.quoteDoc =
                await getQuoteDocument({
                    opportunityId: this.recordId
                });
        } catch (e) {
            console.error(e);
        } finally {
            this.isLoading = false;
        }
    }

    handlePreview() {
        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: {
                pageName: 'filePreview'
            },
            state: {
                selectedRecordId: this.quoteDoc.documentId
            }
        });
    }
}