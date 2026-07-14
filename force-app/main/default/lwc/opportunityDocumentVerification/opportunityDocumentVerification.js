import { LightningElement, api, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getOpportunityContacts from '@salesforce/apex/ApplicantChecklistController2.getOpportunityContacts';
import getVerificationData from '@salesforce/apex/ApplicantChecklistController2.getVerificationData';
import getChecklistFiles from '@salesforce/apex/ApplicantChecklistController2.getChecklistFiles';
import deleteChecklistFile from '@salesforce/apex/ApplicantChecklistController2.deleteChecklistFile';
import saveVerification from '@salesforce/apex/ApplicantChecklistController2.saveVerification';
import getContactChecklistStatus from '@salesforce/apex/ContactChecklistStatusController.getContactChecklistStatus';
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

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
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