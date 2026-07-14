import { LightningElement, api, track, wire } from 'lwc';
import getLatestQuoteAttachment from '@salesforce/apex/StandardQuoteController.getLatestQuoteAttachment';
import sendQuoteEmail from '@salesforce/apex/StandardQuoteController.sendQuoteEmail';

import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';
import LightningConfirm from 'lightning/confirm';

export default class QuoteDocumentManager extends NavigationMixin(LightningElement) {

    @api recordId;
    @api quoteName;

    @track document;
    @track isLoading = true;

    @wire(getLatestQuoteAttachment, { quoteId: '$recordId' })
    wiredDocument({ data, error }) {

        this.isLoading = false;

        if (data) {

this.document = {
    documentId: data.documentId,
    versionId: data.versionId,
    title: data.title,
    createdDate: data.createdDate,
    fileType: data.fileType,
    email: data.email
};

        } else if (error) {

            console.error(error);

            this.showToast(
                'Error',
                error.body?.message || 'Unable to load Quote PDF.',
                'error'
            );
        }
    }

    get hasDocument() {
        return this.document != null;
    }

    handlePreview() {

        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: {
                pageName: 'filePreview'
            },
            state: {
                selectedRecordId: this.document.documentId
            }
        });

    }

    handleDownload() {

        window.open(
            '/sfc/servlet.shepherd/document/download/' +
            this.document.documentId,
            '_blank'
        );

    }

    async handleSendEmail() {

if (!this.document.email) {

    this.showToast(
        'Error',
        'No email address found on the Quote.',
        'error'
    );

    return;
}

const confirmed = await LightningConfirm.open({

    message:
        `Send the latest Quote PDF to\n\n${this.document.email}?`,

    label: 'Send Quote',
    theme: 'info'

});

if (!confirmed) {
    return;
}

        try {

            this.isLoading = true;

            await sendQuoteEmail({
                quoteId: this.recordId,
                contentDocumentId: this.document.documentId
            });

            this.showToast(
                'Success',
                'Quote emailed successfully.',
                'success'
            );

        } catch (error) {

            console.error(error);

            this.showToast(
                'Error',
                error.body?.message || 'Failed to send email.',
                'error'
            );

        } finally {

            this.isLoading = false;

        }

    }

    

    closeAction() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    showToast(title, message, variant) {

        this.dispatchEvent(
            new ShowToastEvent({
                title,
                message,
                variant
            })
        );

    }

}