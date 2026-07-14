import { LightningElement, api, track } from 'lwc';
import getVerificationData from '@salesforce/apex/ApplicantChecklistController.getVerificationData';
import saveVerification from '@salesforce/apex/ApplicantChecklistController.saveVerification';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';

const STATUS_OPTIONS = [
    { label: 'Pending', value: 'Pending' },
    { label: 'Requested', value: 'Requested' },
    { label: 'Received', value: 'Received' },
    { label: 'Verified', value: 'Verified' },
    { label: 'Rejected', value: 'Rejected' },
    { label: 'Not Required', value: 'Not Required' },
    { label: 'Waived', value: 'Waived' }
];

export default class ApplicantDocumentVerification extends LightningElement {

    _recordId;

    @api
    set recordId(value) {

        this._recordId = value;

        if (value) {
            this.loadData();
        }

    }

    get recordId() {
        return this._recordId;
    }

    @track opportunities = [];
    loading = false;
    statusOptions = STATUS_OPTIONS;
    dirtyIds = new Set();

    async loadData() {

        this.loading = true;

        try {

            const data = await getVerificationData({ contactId: this.recordId });

            this.opportunities = data.map(opp => ({
                opportunityId: opp.opportunityId,
                opportunityName: opp.opportunityName,
                stageName: opp.stageName,
                categories: this.groupIntoCategories(opp.items)
            }));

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
            const rowItem = { ...item };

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

    get hasChanges() {
        return this.dirtyIds.size > 0;
    }

    get saveDisabled() {
        return !this.hasChanges;
    }

    get hasOpportunities() {
        return this.opportunities.length > 0;
    }

    handleCancel() {
        this.dispatchEvent(new CloseActionScreenEvent());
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

        await this.loadData();

    } catch (error) {

        this.showToast('Error', this.getError(error), 'error');

    } finally {

        this.loading = false;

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