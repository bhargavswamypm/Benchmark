import { LightningElement, api, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getOpportunityContacts from '@salesforce/apex/ApplicantChecklistController2.getOpportunityContacts';
import getVerificationData from '@salesforce/apex/ApplicantChecklistController2.getVerificationData';
import getChecklistFiles from '@salesforce/apex/ApplicantChecklistController2.getChecklistFiles';
import deleteChecklistFile from '@salesforce/apex/ApplicantChecklistController2.deleteChecklistFile';
import saveVerification from '@salesforce/apex/ApplicantChecklistController2.saveVerification';
import getContactChecklistStatus from '@salesforce/apex/ContactChecklistStatusController.getContactChecklistStatus';
import getAvailableAccountContacts from '@salesforce/apex/OpportunityContactManagerController.getAvailableAccountContacts';
import createAndLinkContacts from '@salesforce/apex/OpportunityContactManagerController.createAndLinkContacts';
import linkExistingContacts from '@salesforce/apex/OpportunityContactManagerController.linkExistingContacts';
import generateChecklistForOpportunity from '@salesforce/apex/OpportunityContactManagerController.generateChecklistForOpportunity';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

const STATUS_OPTIONS = [
    { label: 'Pending', value: 'Pending' },
//    { label: 'Requested', value: 'Requested' },
    { label: 'Received', value: 'Received' },
    { label: 'Verified', value: 'Verified' },
    { label: 'Rejected', value: 'Rejected' }/*,
    { label: 'Not Required', value: 'Not Required' },
    { label: 'Waived', value: 'Waived' }*/
];

const ACCEPTED_FORMATS = ['.pdf', '.png', '.jpg', '.jpeg', '.doc', '.docx'];

export default class OpportunityDocumentVerification extends NavigationMixin(LightningElement) {

    @api recordId; // Opportunity Id, provided automatically on a record page

    @track contactOptions = [];
    @track statusContacts = [];
    @track opportunities = [];

    selectedContactId;
    loadingContacts = true;
    loadingStatus = true;
    loading = false;
    statusOptions = STATUS_OPTIONS;
    acceptedFormats = ACCEPTED_FORMATS;
    dirtyIds = new Set();

    // --- Add Contact modal (multi-row) ---
    @track showAddContactModal = false;
    @track contactRows = [];
    rowCounter = 0;
    savingContact = false;

    // --- Existing Contact modal ---
    @track showExistingContactModal = false;
    @track availableContacts = [];
    loadingAvailableContacts = false;
    selectedExistingContactIds = new Set();

    // --- Generate Checklist ---
    generatingChecklist = false;

    connectedCallback() {
        this.loadContacts();
        this.loadStatus();
    }

    async loadContacts() {

        this.loadingContacts = true;

        try {

            const data = await getOpportunityContacts({ opportunityId: this.recordId });

            this.contactOptions = data.map(c => ({
                label: c.contactName,
                value: c.contactId
            }));

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.loadingContacts = false;

        }

    }

    async loadStatus() {

        this.loadingStatus = true;

        try {

            const results = await getContactChecklistStatus({ opportunityId: this.recordId });

            this.statusContacts = results.map(contact => this.decorateStatusContact(contact));

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.loadingStatus = false;

        }

    }

    decorateStatusContact(contact) {

        return {
            ...contact,
            iconName: contact.isComplete ? 'utility:check' : 'utility:close',
            iconVariant: contact.isComplete ? 'success' : 'error',
            rowClass: contact.isComplete
                ? 'adv-status-row adv-status-row-complete'
                : 'adv-status-row adv-status-row-incomplete'
        };

    }

    get hasContactOptions() {
        return this.contactOptions.length > 0;
    }

    get hasStatusContacts() {
        return this.statusContacts.length > 0;
    }

    get hasSelectedContact() {
        return !!this.selectedContactId;
    }

    get selectedContactName() {
        const match = this.contactOptions.find(o => o.value === this.selectedContactId);
        return match ? match.label : '';
    }

    handleContactChange(event) {
        this.selectContact(event.detail.value);
    }

    handleStatusRowClick(event) {
        event.preventDefault();
        const contactId = event.currentTarget.dataset.contactId;
        this.selectContact(contactId);
    }

    selectContact(contactId) {

        this.selectedContactId = contactId;
        this.dirtyIds = new Set();
        this.opportunities = [];

        this.loadVerificationData();

    }

    handleChangeContact() {

        this.selectedContactId = null;
        this.opportunities = [];
        this.dirtyIds = new Set();

    }

    async loadVerificationData() {

        if (!this.selectedContactId) {
            return;
        }

        this.loading = true;

        try {

            const data = await getVerificationData({
                contactId: this.selectedContactId,
                opportunityId: this.recordId
            });

            const opportunities = data.map(opp => ({
                opportunityId: opp.opportunityId,
                opportunityName: opp.opportunityName,
                stageName: opp.stageName,
                categories: this.groupIntoCategories(opp.items)
            }));

            const allItemIds = data.flatMap(opp => opp.items.map(i => i.applicantChecklistId));

            const files = allItemIds.length
                ? await getChecklistFiles({ applicantChecklistIds: allItemIds })
                : [];

            this.opportunities = this.mergeFiles(opportunities, files);

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.loading = false;

        }

    }

    groupIntoCategories(items) {

        const categoryMap = new Map();

        items.forEach(item => {

            const categoryName = item.category || 'Uncategorized';

            if (!categoryMap.has(categoryName)) {
                categoryMap.set(categoryName, {
                    categoryName,
                    mandatory: [],
                    anyOneGroups: new Map(),
                    optional: []
                });
            }

            const bucket = categoryMap.get(categoryName);
            const rowItem = { ...item, files: [], hasFiles: false };

            if (item.requirementRule === 'ALL') {

                bucket.mandatory.push(rowItem);

            } else if (item.requirementRule === 'ANY_ONE') {

                const groupNum = item.groupNumber || 1;

                if (!bucket.anyOneGroups.has(groupNum)) {
                    bucket.anyOneGroups.set(groupNum, []);
                }

                bucket.anyOneGroups.get(groupNum).push(rowItem);

            } else {

                bucket.optional.push(rowItem);

            }

        });

        return Array.from(categoryMap.values()).map(category => ({
            categoryName: category.categoryName,
            mandatory: category.mandatory,
            optional: category.optional,
            anyOneGroups: Array.from(category.anyOneGroups.entries())
                .sort((a, b) => a[0] - b[0])
                .map(([groupNumber, docs]) => ({
                    groupKey: `group-${groupNumber}`,
                    groupLabel: groupNumber === 1
                        ? 'Choose Any One'
                        : `Choose Any One (${groupNumber})`,
                    documents: docs
                })),
            hasMandatory: category.mandatory.length > 0,
            hasOptional: category.optional.length > 0
        }));

    }

    mergeFiles(opportunities, files) {

        const filesByItemId = new Map();

        files.forEach(f => {

            if (!filesByItemId.has(f.applicantChecklistId)) {
                filesByItemId.set(f.applicantChecklistId, []);
            }

            filesByItemId.get(f.applicantChecklistId).push(f);

        });

        const attach = doc => ({
            ...doc,
            files: filesByItemId.get(doc.applicantChecklistId) || [],
            hasFiles: (filesByItemId.get(doc.applicantChecklistId) || []).length > 0
        });

        return opportunities.map(opp => ({
            ...opp,
            categories: opp.categories.map(category => ({
                ...category,
                mandatory: category.mandatory.map(attach),
                optional: category.optional.map(attach),
                anyOneGroups: category.anyOneGroups.map(group => ({
                    ...group,
                    documents: group.documents.map(attach)
                }))
            }))
        }));

    }

    handleStatusChange(event) {

        const itemId = event.currentTarget.dataset.itemId;
        const newValue = event.detail.value;

        this.updateItem(itemId, 'status', newValue);

    }

    handleRemarksChange(event) {

        const itemId = event.currentTarget.dataset.itemId;
        const newValue = event.target.value;

        this.updateItem(itemId, 'remarks', newValue);

    }

    updateItem(itemId, field, value) {

        this.dirtyIds.add(itemId);

        this.opportunities = this.opportunities.map(opp => ({
            ...opp,
            categories: opp.categories.map(category => ({
                ...category,
                mandatory: category.mandatory.map(doc =>
                    doc.applicantChecklistId === itemId ? { ...doc, [field]: value } : doc
                ),
                optional: category.optional.map(doc =>
                    doc.applicantChecklistId === itemId ? { ...doc, [field]: value } : doc
                ),
                anyOneGroups: category.anyOneGroups.map(group => ({
                    ...group,
                    documents: group.documents.map(doc =>
                        doc.applicantChecklistId === itemId ? { ...doc, [field]: value } : doc
                    )
                }))
            }))
        }));

    }

    handleUploadFinished(event) {

        const itemId = event.currentTarget.dataset.itemId;
        const uploadedFiles = event.detail.files;

        if (!uploadedFiles || !uploadedFiles.length) {
            return;
        }

        this.showToast('Success', `${uploadedFiles.length} file(s) uploaded.`, 'success');

        this.refreshFilesForItem(itemId);

    }

    handlePreviewFile(event) {

        event.preventDefault();

        const contentDocumentId = event.currentTarget.dataset.docId;

        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: {
                pageName: 'filePreview'
            },
            state: {
                selectedRecordId: contentDocumentId
            }
        });

    }

    async handleDeleteFile(event) {

        const contentDocumentId = event.currentTarget.dataset.docId;
        const itemId = event.currentTarget.dataset.itemId;
        const fileName = event.currentTarget.dataset.fileName || 'this file';

        // eslint-disable-next-line no-alert
        const confirmed = window.confirm(
            `Delete "${fileName}"? This cannot be undone.`
        );

        if (!confirmed) {
            return;
        }

        try {

            await deleteChecklistFile({ contentDocumentId });

            this.showToast('Success', 'File removed.', 'success');

            await this.refreshFilesForItem(itemId, true);

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        }

    }

    async refreshFilesForItem(itemId, resetStatusIfEmpty) {

        try {

            const files = await getChecklistFiles({ applicantChecklistIds: [itemId] });

            const attach = doc => {

                if (doc.applicantChecklistId !== itemId) {
                    return doc;
                }

                const updatedDoc = { ...doc, files, hasFiles: files.length > 0 };

                if (resetStatusIfEmpty && files.length === 0 && doc.status !== 'Pending') {
                    updatedDoc.status = 'Pending';
                    this.dirtyIds.add(itemId);
                }

                return updatedDoc;

            };

            this.opportunities = this.opportunities.map(opp => ({
                ...opp,
                categories: opp.categories.map(category => ({
                    ...category,
                    mandatory: category.mandatory.map(attach),
                    optional: category.optional.map(attach),
                    anyOneGroups: category.anyOneGroups.map(group => ({
                        ...group,
                        documents: group.documents.map(attach)
                    }))
                }))
            }));

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        }

    }

    get hasChanges() {
        return this.dirtyIds.size > 0;
    }

    get saveDisabled() {
        return !this.hasChanges;
    }

    get hasOpportunities() {
        return this.opportunities.length > 0;
    }

    async handleSave() {

        const applicantChecklistIds = [];
        const statuses = [];
        const remarksList = [];

        this.opportunities.forEach(opp => {
            opp.categories.forEach(category => {

                const allDocs = [
                    ...category.mandatory,
                    ...category.optional,
                    ...category.anyOneGroups.flatMap(g => g.documents)
                ];

                allDocs.forEach(doc => {
                    if (this.dirtyIds.has(doc.applicantChecklistId)) {
                        applicantChecklistIds.push(doc.applicantChecklistId);
                        statuses.push(doc.status);
                        remarksList.push(doc.remarks || '');
                    }
                });

            });
        });

        if (applicantChecklistIds.length === 0) {
            return;
        }

        this.loading = true;

        try {

            await saveVerification({
                applicantChecklistIds,
                statuses,
                remarksList
            });

            this.dirtyIds = new Set();

            this.showToast('Success', 'Document verification saved.', 'success');

            await this.loadVerificationData();
            await this.loadStatus();

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.loading = false;

        }

    }

    handleCancel() {
         

        this.dirtyIds = new Set();

        this.showToast('Cancelled', 'Unsaved changes were discarded.', 'info');

        this.loadVerificationData();

    }

    async handleSubmit() {

        if (this.hasChanges) {
            await this.handleSave();
        } else {
            await this.loadStatus();
        }

        const current = this.statusContacts.find(
            c => c.contactId === this.selectedContactId
        );

        if (!current) {
            this.showToast(
                'Error',
                'Could not determine checklist completeness for this contact.',
                'error'
            );
            return;
        }

        if (current.isComplete) {

            this.showToast(
                'Ready to Submit',
                current.detail || 'All mandatory and any-one requirements are verified.',
                'success'
            );

        } else {

            this.showToast(
                'Incomplete Checklist',
                current.detail || 'Some requirements are still outstanding.',
                'warning'
            );

        }

    }

    //-------------------------------------------------------
    // Add Contact modal (multi-row)
    //-------------------------------------------------------

    openAddContactModal() {
        this.rowCounter = 0;
        this.contactRows = [this.newEmptyRow()];
        this.showAddContactModal = true;
    }

    closeAddContactModal() {
        this.showAddContactModal = false;
    }

    newEmptyRow() {
    this.rowCounter += 1;

    return {
        key: `row-${this.rowCounter}`,
        showDelete: this.rowCounter > 1
    };
}
    handleAddRow() {
    this.contactRows = [
        ...this.contactRows,
        {
            key: Date.now().toString(),
            showDelete: true
        }
    ];

    this.contactRows = this.contactRows.map((row, index) => ({
    ...row,
    showDelete: index > 0
}));
}

   handleRemoveRow(event) {

    if (this.contactRows.length === 1) {
        return;
    }

    const rowKey = event.currentTarget.dataset.rowKey;

    this.contactRows = this.contactRows.filter(
        row => row.key !== rowKey
    );

    this.contactRows = this.contactRows.map((row, index) => ({
    ...row,
    showDelete: index > 0
}));
}

    get saveContactDisabled() {
        return this.savingContact;
    }

    // Reads the live value straight off each rendered <input> at Save time -
    // plain native inputs, not lightning-input, so there's no shadow-DOM /
    // reactive-property lag between what's on screen and what .value returns.
    // Groups the 3 inputs per row back together using their shared
    // data-row-key.
    getRowsFromDom() {

        const inputs = this.template.querySelectorAll(
            '.adv-add-contact-table input[data-row-key]'
        );

        const rowMap = new Map();

        inputs.forEach(input => {

            const rowKey = input.dataset.rowKey;
            const field = input.dataset.field;

            if (!rowMap.has(rowKey)) {
                rowMap.set(rowKey, { key: rowKey, name: '', email: '', phone: '' });
            }

            rowMap.get(rowKey)[field] = (input.value || '').trim();

        });

        return Array.from(rowMap.values()).filter(r => r.name || r.email || r.phone);

    }

    // Adds the small red "duplicate" bubble to one specific row/field's
    // wrapper (e.g. row 6's phone field only) rather than every field on
    // the table.
    markDuplicateField(rowKey, field) {

        if (!rowKey) {
            return;
        }

        const wrap = this.template.querySelector(
            `.adv-field-wrap[data-row-key="${rowKey}"][data-field="${field}"]`
        );

        if (wrap) {
            wrap.classList.add('duplicate-field');
        }

    }

    // Clears every duplicate bubble on the table - called at the start of
    // each Save attempt so stale marks from a previous try don't linger.
    clearDuplicateMarks() {

        this.template
            .querySelectorAll('.adv-field-wrap.duplicate-field')
            .forEach(el => el.classList.remove('duplicate-field'));

    }

    // Apex sends back "DUPLICATE_CONTACT_JSON:{...}" (see
    // OpportunityContactManagerController.createAndLinkContacts) when a
    // duplicate Email/Phone is found. Pulls the JSON payload back out so
    // the exact offending row(s)/field(s) can be flagged instead of just
    // showing a count.
    parseDuplicateError(message) {

        const prefix = 'DUPLICATE_CONTACT_JSON:';

        if (!message || !message.startsWith(prefix)) {
            return null;
        }

        try {
            return JSON.parse(message.substring(prefix.length));
        } catch (e) {
            return null;
        }

    }

    // rows is the same array (with .key) that was used to build the payload
    // sent to Apex, so row index lines up exactly with the indexes Apex
    // returns.
    handleSaveContactError(error, rows) {

        const message = this.getError(error);
        const duplicateInfo = this.parseDuplicateError(message);

        if (!duplicateInfo) {
            this.showToast('Error', message, 'error');
            return;
        }

        (duplicateInfo.emailDuplicateRows || []).forEach(index => {
            this.markDuplicateField(rows[index] && rows[index].key, 'email');
        });

        (duplicateInfo.phoneDuplicateRows || []).forEach(index => {
            this.markDuplicateField(rows[index] && rows[index].key, 'phone');
        });

        const parts = [];

        if (duplicateInfo.emailCount > 0) {
            parts.push(
                `Duplicate Email${duplicateInfo.emailCount > 1 ? 's' : ''} Found (${duplicateInfo.emailCount} record${duplicateInfo.emailCount > 1 ? 's' : ''})`
            );
        }

        if (duplicateInfo.phoneCount > 0) {
            parts.push(
                `Duplicate Phone${duplicateInfo.phoneCount > 1 ? 's' : ''} Found (${duplicateInfo.phoneCount} record${duplicateInfo.phoneCount > 1 ? 's' : ''})`
            );
        }

        this.showToast('Error', parts.join('\n'), 'error');

    }

    async handleSaveNewContact() {

        const rows = this.getRowsFromDom();

        if (rows.length === 0) {
            this.showToast('Error', 'Add at least one contact row.', 'error');
            return;
        }

        const incompleteRow = rows.find(
            r => !(r.name && r.email && r.phone)
        );

        if (incompleteRow) {
            this.showToast('Error', 'Every row needs Name, Email and Phone filled in.', 'error');
            return;
        }

        this.clearDuplicateMarks();

        this.savingContact = true;

        try {

            const payload = rows.map(r => ({
                fullName: r.name,
                email: r.email,
                phone: r.phone
            }));

            await createAndLinkContacts({
                opportunityId: this.recordId,
                contactsJson: JSON.stringify(payload)
            });

            this.showToast(
                'Success',
                `${rows.length} contact${rows.length > 1 ? 's' : ''} created and added to this Opportunity.`,
                'success'
            );

            this.showAddContactModal = false;

            await this.loadContacts();
            await this.loadStatus();

        } catch (error) {

            this.handleSaveContactError(error, rows);

        } finally {

            this.savingContact = false;

        }

    }

    // Fired on change for an email/phone input - clears the duplicate
    // bubble on just that one field. If the row still has a real duplicate
    // after the next Save, it gets flagged again; if not, it stays clear.
    handleInputChange(event) {

        const wrap = event.target.closest('.adv-field-wrap');

        if (wrap) {
            wrap.classList.remove('duplicate-field');
        }

    }
    //-------------------------------------------------------
    // Generate Checklist
    //-------------------------------------------------------

    async handleGenerateChecklist() {

        this.generatingChecklist = true;

        try {

            await generateChecklistForOpportunity({ opportunityId: this.recordId });

            this.showToast(
                'Success',
                'Checklist generated for all contacts on this Opportunity.',
                'success'
            );

            await this.loadContacts();
            await this.loadStatus();

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.generatingChecklist = false;

        }

    }

    //-------------------------------------------------------
    // Existing Contact modal
    //-------------------------------------------------------

    async openExistingContactModal() {

        this.selectedExistingContactIds = new Set();
        this.showExistingContactModal = true;

        await this.loadAvailableContacts();

    }

    closeExistingContactModal() {
        this.showExistingContactModal = false;
    }

    async loadAvailableContacts() {

        this.loadingAvailableContacts = true;

        try {

            const data = await getAvailableAccountContacts({ opportunityId: this.recordId });

            this.availableContacts = data.map(c => ({
    ...c,
    checked: false,
    displayLabel:
        `${c.contactName || ''} | ${c.email || 'No Email'} | ${c.phone || 'No Phone'}`
}));

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.loadingAvailableContacts = false;

        }

    }

    get hasAvailableContacts() {
        return this.availableContacts.length > 0;
    }

    handleExistingContactToggle(event) {

        const contactId = event.currentTarget.dataset.contactId;
        const checked = event.target.checked;

        if (checked) {
            this.selectedExistingContactIds.add(contactId);
        } else {
            this.selectedExistingContactIds.delete(contactId);
        }

        this.availableContacts = this.availableContacts.map(c =>
            c.contactId === contactId ? { ...c, checked } : c
        );

    }

    get linkContactsDisabled() {
        return this.loadingAvailableContacts || this.selectedExistingContactIds.size === 0;
    }

    async handleLinkExistingContacts() {

        this.loadingAvailableContacts = true;

        try {

            await linkExistingContacts({
                opportunityId: this.recordId,
                contactIds: Array.from(this.selectedExistingContactIds)
            });

            this.showToast('Success', 'Selected contact(s) added to this Opportunity.', 'success');

            this.showExistingContactModal = false;

            await this.loadContacts();
            await this.loadStatus();

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.loadingAvailableContacts = false;

        }

    }

showToast(title, message, variant) {
    this.dispatchEvent(
        new ShowToastEvent({
            title,
            message,
            variant,
            mode: 'dismissable'
        })
    );
}
    getError(error) {

        if (error?.body?.pageErrors?.length) {
            return error.body.pageErrors[0].message;
        }

        if (error?.body?.fieldErrors) {

            const fieldErrorList = Object.values(error.body.fieldErrors).flat();

            if (fieldErrorList.length) {
                return fieldErrorList[0].message;
            }

        }

        if (error?.body?.message) {
            return error.body.message;
        }

        if (error?.message) {
            return error.message;
        }

        return 'Unknown Error';

    }

}