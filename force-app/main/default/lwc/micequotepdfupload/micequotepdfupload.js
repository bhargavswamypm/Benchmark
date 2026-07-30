import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import { CloseActionScreenEvent } from 'lightning/actions';

import getQuoteDocument from '@salesforce/apex/MiceQuoteDocumentController.getQuoteDocument';
import tagQuoteDocument from '@salesforce/apex/MiceQuoteDocumentController.tagQuoteDocument';
import replaceQuoteDocument from '@salesforce/apex/MiceQuoteDocumentController.replaceQuoteDocument';
import submitForApproval from '@salesforce/apex/MiceQuoteDocumentController.submitForApproval';
import sendQuoteEmail from '@salesforce/apex/MiceQuoteDocumentController.sendQuoteEmail';

const STATUS_NOT_SUBMITTED = 'Not Submitted';
const STATUS_PENDING = 'Pending Approval';
const STATUS_APPROVED = 'Approved';
const STATUS_REJECTED = 'Rejected';

export default class SendQuoteModal extends NavigationMixin(LightningElement) {
_recordId;
    isLoading = false;
    isProcessing = false;
    processingLabel = '';

    acceptedFormats = ['.pdf'];
    quoteDoc;
    showEmailConfirm = false;

    @api
    set recordId(value) {
        this._recordId = value;
        if (value) {
            this.init();
        }
    }
    get recordId() {
        return this._recordId;
    }
    connectedCallback() {}

    async init() {
        this.isLoading = true;
        try {
            await this.refreshDocumentState();
        } catch (e) {
            this.notify('Error', this.errorMessage(e), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    async refreshDocumentState() {
        const doc = await getQuoteDocument({ opportunityId: this.recordId });
        this.quoteDoc = doc || null;
    }

    get hasFile() {
        return !!this.quoteDoc;
    }

    get approvalStatus() {
        return this.quoteDoc ? this.quoteDoc.approvalStatus : null;
    }
    get emailSent() {
        return this.quoteDoc ? this.quoteDoc.emailSent : false;
    }

    get isCase1NoFile() {
        return !this.hasFile;
    }

    get isNotSubmitted() {
        return this.hasFile && this.approvalStatus === STATUS_NOT_SUBMITTED;
    }

    get isPending() {
        return this.hasFile && this.approvalStatus === STATUS_PENDING;
    }

    get isApproved() {
        return this.hasFile && this.approvalStatus === STATUS_APPROVED;
    }

    get isRejected() {
        return this.hasFile && this.approvalStatus === STATUS_REJECTED;
    }

    get showActionRow() {
        return this.hasFile;
    }

    get canReplace() {
        return this.isNotSubmitted ||
               this.isRejected ||
               this.emailSent;
    }

    get canSubmit() {
        return this.isNotSubmitted ||
               this.isRejected;
    }

    get canEmail() {
        return this.isApproved && !this.emailSent;
    }

    get isSubmitDisabled() {
        return !this.canSubmit || this.isProcessing;
    }

    get isReplaceDisabled() {
        return !this.canReplace || this.isProcessing;
    }

    get isEmailDisabled() {
        return !this.canEmail || this.isProcessing;
    }

    get showSubmitButton() {
        return !this.isApproved || this.emailSent;
    }
    get showReplaceButton() {
        return !this.isApproved || this.emailSent;
    }

    get statusBadgeClass() {
        const base = 'status-badge';
        if (this.isPending) return base + ' status-warning';
        if (this.isApproved) return base + ' status-success';
        if (this.isRejected) return base + ' status-error';
        return base + ' status-inverse';
    }

    async handleUploadFinished(event) {
        const uploadedFiles = event.detail.files;
        if (!uploadedFiles || uploadedFiles.length === 0) {
            return;
        }
        const contentDocumentId = uploadedFiles[0].documentId;

        this.isProcessing = true;
        this.processingLabel = 'Finalizing...';
        try {
            await tagQuoteDocument({ contentDocumentId });
            this.notify('Success', 'Quote file saved.', 'success');
            await this.refreshDocumentState();
        } catch (e) {
            this.notify('Save failed', this.errorMessage(e), 'error');
        } finally {
            this.isProcessing = false;
            this.processingLabel = '';
        }
    }

    handleReplaceClick() {
        if (this.isReplaceDisabled) {
            return;
        }
        this.template.querySelector('input[data-id="replaceInput"]').click();
    }

    async handleReplaceFileSelected(event) {
        const file = event.target.files[0];
        if (!file) {
            return;
        }

        this.isProcessing = true;
        this.processingLabel = 'Replacing file...';
        try {
            const base64 = await this.readFileAsBase64(file);
            await replaceQuoteDocument({
                opportunityId: this.recordId,
                contentDocumentId: this.quoteDoc.documentId,
                fileName: file.name,
                fileBase64: base64
            });
            this.notify('Success', 'Quote file replaced.', 'success');
            await this.refreshDocumentState();
        } catch (e) {
            this.notify('Replace failed', this.errorMessage(e), 'error');
        } finally {
            this.isProcessing = false;
            this.processingLabel = '';
            event.target.value = null;
        }
    }

    readFileAsBase64(file) {
        return new Promise((resolve, reject) => {
            const reader = new FileReader();
            reader.onload = () => {
                const result = reader.result;
                resolve(result.substring(result.indexOf(',') + 1));
            };
            reader.onerror = reject;
            reader.readAsDataURL(file);
        });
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

    async handleSubmitForApproval() {
        if (this.isSubmitDisabled) {
            return;
        }
        this.isProcessing = true;
        this.processingLabel = 'Submitting for approval...';
        try {
            await submitForApproval({ opportunityId: this.recordId });
            this.notify('Success', 'Submitted for approval. Stage moved to Internal Approval.', 'success');
            this.dispatchEvent(new CloseActionScreenEvent());
        } catch (e) {
            this.notify('Submit failed', this.errorMessage(e), 'error');
            this.isProcessing = false;
            this.processingLabel = '';
        }
    }

    handleShowEmailConfirm() {
        if (this.isEmailDisabled) {
            return;
        }
        this.showEmailConfirm = true;
    }

    handleCancelEmailConfirm() {
        this.showEmailConfirm = false;
    }

    async handleSendEmail() {
        this.showEmailConfirm = false;

        if (!this.quoteDoc.email) {
            this.notify('Error', 'No email address found on the Primary Contact.', 'error');
            return;
        }

        this.isProcessing = true;
        this.processingLabel = 'Sending email...';
        try {
            await sendQuoteEmail({
                opportunityId: this.recordId,
                contentDocumentId: this.quoteDoc.documentId
            });
            this.notify('Success', 'Quote emailed successfully.', 'success');
            await this.refreshDocumentState();
        } catch (e) {
            this.notify('Send failed', this.errorMessage(e), 'error');
        } finally {
            this.isProcessing = false;
            this.processingLabel = '';
        }
    }

    closeAction() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    notify(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    errorMessage(e) {
        if (e && e.body && e.body.message) {
            return e.body.message;
        }
        return (e && e.message) || 'Unknown error';
    }
}