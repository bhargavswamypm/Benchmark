import { LightningElement, api, wire, track } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import CAMPAIGN_NAME_FIELD from '@salesforce/schema/Campaign.Name';
import getTemplates       from '@salesforce/apex/WhatsAppCampaignController.getTemplates';
import getRecipientCount  from '@salesforce/apex/WhatsAppCampaignController.getRecipientCount';
import sendCampaignMessage from '@salesforce/apex/WhatsAppCampaignController.sendCampaignMessage';

// Max suggested chips shown below the picklist
const MAX_SUGGESTIONS = 3;

export default class SendWhatsAppCampaign extends LightningElement {

    @api recordId;

    // ── State ─────────────────────────────────────────────────────
    @track templates          = [];          // {label, value, previewText, languageCode}[]
    @track selectedTemplateName = '';
    @track recipientCount     = 0;
    @track isLoading          = true;
    @track isSent             = false;
    @track errorMessage       = '';
    @track successMessage     = '';

    // ── Campaign name via wire ────────────────────────────────────
    @wire(getRecord, {
        recordId : '$recordId',
        fields   : [CAMPAIGN_NAME_FIELD]
    })
    wiredCampaign({ error, data }) {
        if (data) {
            this._campaignName = getFieldValue(data, CAMPAIGN_NAME_FIELD);
        }
    }

    // ── Load templates + recipient count on mount ─────────────────
    connectedCallback() {
        this._loadData();
    }

    async _loadData() {
        this.isLoading = true;
        try {
            const [tplRaw, count] = await Promise.all([
                getTemplates(),
                getRecipientCount({ campaignId: this.recordId })
            ]);

            this.templates = (tplRaw || []).map(t => ({
                label        : t.MasterLabel,
                value        : t.Template_Name__c,
                previewText  : t.Preview_Text__c  || '(No preview available)',
                languageCode : t.Language_Code__c || 'en_US',
                variable :     t.Variable_Exists__c || false
            }));

            this.recipientCount = count || 0;
        } catch (err) {
            this.errorMessage = 'Failed to load data: ' + this._extractError(err);
        } finally {
            this.isLoading = false;
        }
    }

    // ── Computed ──────────────────────────────────────────────────
    get campaignName() {
        return this._campaignName || this.recordId;
    }

    get selectedTemplate() {
        if (!this.selectedTemplateName) return null;
        return this.templates.find(t => t.value === this.selectedTemplateName) || null;
    }

    get suggestedTemplates() {
        return this.templates.slice(0, MAX_SUGGESTIONS);
    }

    get isSendDisabled() {
        return !this.selectedTemplateName || this.recipientCount === 0;
    }

    // ── Handlers ──────────────────────────────────────────────────
    handleTemplateChange(evt) {
        this.selectedTemplateName = evt.target.value;
        this.errorMessage  = '';
    }

    handleSuggestionClick(evt) {
        const val = evt.currentTarget.dataset.value;
        this.selectedTemplateName = val;
        // Sync the <select> element visually
        const sel = this.template.querySelector('select');
        if (sel) sel.value = val;
        this.errorMessage = '';
    }

async handleSend() {
    if (!this.selectedTemplateName) {
        this.errorMessage = 'Please choose a WhatsApp template before sending.';
        return;
    }
    if (this.recipientCount === 0) {
        this.errorMessage = 'No members with "Yet to be Sent" status found in this campaign.';
        return;
    }

    this.isLoading = true;
    this.errorMessage = '';

    try {
        const result = await sendCampaignMessage({
            campaignId   : this.recordId,
            templateName : this.selectedTemplateName
        });

        if (result && result.startsWith('ERROR')) {
            // Stay open only on error so user can see what went wrong
            this.isLoading    = false;
            this.errorMessage = result.replace('ERROR: ', '');
        } else {
            // Fire toast first, then close
            this.dispatchEvent(new ShowToastEvent({
                title   : 'Campaign Launched 🚀',
                message : result.replace('SUCCESS: ', ''),
                variant : 'success',
                mode    : 'sticky'
            }));
            this.dispatchEvent(new CustomEvent('close'));
        }
    } catch (err) {
        this.isLoading    = false;
        this.errorMessage = 'Send failed: ' + this._extractError(err);
    }
}

    handleCancel() {
        this.dispatchEvent(new CloseActionScreenEvent());
        this.dispatchEvent(new CustomEvent('close'));
    }

    // ── Utility ───────────────────────────────────────────────────
    _extractError(err) {
        if (!err) return 'Unknown error';
        if (err.body && err.body.message) return err.body.message;
        if (err.message) return err.message;
        return JSON.stringify(err);
    }

    _campaignName = '';
}