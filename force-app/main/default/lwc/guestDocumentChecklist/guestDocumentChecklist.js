import { LightningElement, track, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import getChecklist from '@salesforce/apex/GuestChecklistPortalController.getChecklist';
import getChecklistFiles from '@salesforce/apex/GuestChecklistPortalController.getChecklistFiles';
import saveStagedFiles from '@salesforce/apex/GuestChecklistPortalController.saveStagedFiles';
import getFilePreviewData from '@salesforce/apex/GuestChecklistPortalController.getFilePreviewData';
import deleteChecklistFile from '@salesforce/apex/GuestChecklistPortalController.deleteChecklistFile';
import TopLetterheadImage from '@salesforce/resourceUrl/TopLetterheadImage';
import BottomLetterheadImage from '@salesforce/resourceUrl/BottomLetterheadImage';

const ACCEPTED_FORMATS = ['.pdf', '.png', '.jpg', '.jpeg']// '.doc', '.docx'];

// The URL parameter that carries the base64 combined id, e.g.
// https://yoursite.my.site.com/documents?id=MDAzeHgwMDAwMDA0VDFBOjAwNnh4MDAwMDAwOEFCQw==
const URL_PARAM_NAME = 'id';

const MIME_BY_EXTENSION = {
    pdf: 'application/pdf',
    png: 'image/png',
    jpg: 'image/jpeg',
    jpeg: 'image/jpeg',
    gif: 'image/gif',
    doc: 'application/msword',
    docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
};

let tempIdCounter = 0;

async function base64ToObjectUrl(base64, mimeType) {

    const binary = atob(base64);
    const length = binary.length;
    const bytes = new Uint8Array(length);

    for (let i = 0; i < length; i++) {
        bytes[i] = binary.charCodeAt(i);
    }

    const blob = new Blob([bytes], { type: mimeType });

    return URL.createObjectURL(blob);

}

function getMimeType(fileName) {

    const extension = (fileName.split('.').pop() || '').toLowerCase();

    return MIME_BY_EXTENSION[extension] || 'application/octet-stream';

}

function getPreviewMode(mimeType) {

    if (mimeType.startsWith('image/')) {
        return 'image';
    }

    if (mimeType === 'application/pdf') {
        return 'pdf';
    }

    if (mimeType === 'application/docx') {
        return 'docx';
    }

    return 'unsupported';

}

export default class GuestDocumentChecklist extends LightningElement {

    topLetterheadImage = TopLetterheadImage;
    bottomLetterheadImage = BottomLetterheadImage;

    @track categories = [];

    contactName = '';
    opportunityName = '';
    stageName = '';
    statusLabel = '';
    detailText = '';
    mandatoryTotal = 0;
    mandatoryUploaded = 0;

    anyOneTotal = 0;
    anyOneSatisfied = 0;

    hasRejected = false;
    allVerified = false;

    // Session-only: resets on page reload by design (confirmed with user).
    // The "Completed" family of badges only shows after the applicant has
    // explicitly clicked Submit, not just because the data happens to be complete.
    hasSubmittedClick = false;
    showVerificationPopup = false;
    verificationTitle = '';
    verificationMessage = '';
    verificationMissingDocs = [];

    // Staged files live here only — nothing in this map has touched
    // Salesforce. Keyed by applicantChecklistId, each entry is an array of
    // { tempId, fileName, base64Data, mimeType }.
    stagedFilesByItemId = {};
    saving = false;

    // Inline banner replaces ShowToastEvent, which doesn't reliably render
    // on Experience Cloud guest sites — this is guaranteed to be visible
    // since it's just a DOM element in our own template, not dependent on
    // any site-level toast infrastructure.
    banner = { visible: false, variant: 'info', text: '' };
    bannerTimeoutId;

    previewModal = {
        open: false,
        loading: false,
        fileName: '',
        mode: '',
        objectUrl: '',
        errorMessage: ''
    };

    encodedId;
    loading = true;
    errorMessage;
    acceptedFormats = ACCEPTED_FORMATS;

    @wire(CurrentPageReference)
    getPageReference(pageRef) {

        const idFromUrl = pageRef?.state?.[URL_PARAM_NAME];

        if (idFromUrl && idFromUrl !== this.encodedId) {
            this.encodedId = idFromUrl;
            this.loadChecklist();
        } else if (!idFromUrl && !this.encodedId) {
            this.loading = false;
            this.errorMessage = 'This link is missing required information. Please use the link provided to you.';
        }

    }

    get hasError() {
        return !!this.errorMessage;
    }

    get hasCategories() {
        return this.categories.length > 0;
    }

    get statusBadgeClass() {
        return 'gdc-status-badge ' + this.computeOverallStatus().cls;
    }

    get overallStatusText() {
        return this.computeOverallStatus().text;
    }

    get stagedFileCount() {

        let count = 0;

        Object.values(this.stagedFilesByItemId).forEach(list => {
            count += list.length;
        });

        return count;

    }

    get hasStagedFiles() {
        return this.stagedFileCount > 0;
    }

    get saveButtonLabel() {
        return this.hasStagedFiles ? `Save (${this.stagedFileCount})` : 'Save';
    }

    get saveDisabled() {
        return this.loading || this.saving || !this.hasStagedFiles;
    }

    computeOverallStatus() {

        if (this.hasRejected) {
            return {
                text: 'Action Required',
                cls: 'gdc-status-rejected'
            };
        }

        if (this.allVerified) {
            return {
                text: 'Verified',
                cls: 'gdc-status-verified'
            };
        }

        if (
            this.mandatoryUploaded === this.mandatoryTotal &&
            this.anyOneSatisfied === this.anyOneTotal
        ) {

            return {
                text: 'Completed • Under Review',
                cls: 'gdc-status-review'
            };

        }

        return {
            text: 'Incomplete',
            cls: 'gdc-status-incomplete'
        };

    }

    get submitDisabled() {
        return this.loading;
    }

    async loadChecklist() {

        this.loading = true;
        this.errorMessage = undefined;

        try {

            const data = await getChecklist({ encodedId: this.encodedId });

            this.contactName = data.contactName;
            this.opportunityName = data.opportunityName;
            this.stageName = data.stageName;
            this.statusLabel = data.statusLabel;
            this.detailText = data.detail;
            this.isComplete = data.isComplete;
            this.isVerifiedComplete = data.isVerifiedComplete;
            this.hasRejected = data.hasRejected;

            const categories = this.groupIntoCategories(data.items);

            const allItemIds = data.items.map(i => i.applicantChecklistId);

            const files = allItemIds.length
                ? await getChecklistFiles({ encodedId: this.encodedId, applicantChecklistIds: allItemIds })
                : [];

            this.categories = this.mergeFiles(categories, files);

        } catch (error) {

            this.errorMessage = this.getError(error);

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

    mergeFiles(categories, files) {

        const filesByItemId = new Map();

        files.forEach(f => {

            if (!filesByItemId.has(f.applicantChecklistId)) {
                filesByItemId.set(f.applicantChecklistId, []);
            }

            filesByItemId.get(f.applicantChecklistId).push(f);

        });

        const attach = doc => {

            const docFiles = filesByItemId.get(doc.applicantChecklistId) || [];
            const stagedFiles = this.stagedFilesByItemId[doc.applicantChecklistId] || [];

            const hasFiles = docFiles.length > 0;

            const updatedDoc = {
                ...doc,
                files: docFiles,
                stagedFiles,
                hasStagedFiles: stagedFiles.length > 0,
                hasFiles,
                canUpload: !doc.isLocked,
                canDelete: !doc.isLocked
            };

            updatedDoc.displayStatus = this.getDisplayStatus(updatedDoc);
            updatedDoc.statusBadgeClass = this.getItemStatusClass(updatedDoc.displayStatus);

            return updatedDoc;

        };

        // Reset counts
        this.mandatoryTotal = 0;
        this.mandatoryUploaded = 0;

        this.anyOneTotal = 0;
        this.anyOneSatisfied = 0;

        this.hasRejected = false;

        let verifiedCount = 0;
        let totalDocs = 0;

        const updatedCategories = categories.map(category => {

            category.mandatory.forEach(doc => {

                totalDocs++;

                const attached = attach(doc);

                if (attached.displayStatus === 'Rejected') {
                    this.hasRejected = true;
                }

                if (attached.displayStatus === 'Verified') {
                    verifiedCount++;
                }

                this.mandatoryTotal++;

                if (attached.hasFiles) {
                    this.mandatoryUploaded++;
                }

            });

            category.anyOneGroups.forEach(group => {

                this.anyOneTotal++;

                let satisfied = false;

                group.documents.forEach(doc => {

                    totalDocs++;

                    const attached = attach(doc);

                    if (attached.displayStatus === 'Rejected') {
                        this.hasRejected = true;
                    }

                    if (attached.displayStatus === 'Verified') {
                        verifiedCount++;
                    }

                    if (attached.hasFiles) {
                        satisfied = true;
                    }

                });

                if (satisfied) {
                    this.anyOneSatisfied++;
                }

            });

            category.optional.forEach(doc => {

                totalDocs++;

                const attached = attach(doc);

                if (attached.displayStatus === 'Rejected') {
                    this.hasRejected = true;
                }

                if (attached.displayStatus === 'Verified') {
                    verifiedCount++;
                }

            });

            return {

                ...category,

                mandatory: category.mandatory.map(attach),

                optional: category.optional.map(attach),

                anyOneGroups: category.anyOneGroups.map(group => ({

                    ...group,

                    documents: group.documents.map(attach)

                }))

            };

        });

        this.allVerified = verifiedCount === totalDocs && totalDocs > 0;

        this.detailText = `Required: ${this.mandatoryUploaded}/${this.mandatoryTotal} uploaded`;

        if (this.anyOneTotal > 0) {
            this.detailText += ` • Choose-one groups: ${this.anyOneSatisfied}/${this.anyOneTotal} satisfied`;
        }

        return updatedCategories;

    }

    getDisplayStatus(doc) {

        // Verified always wins
        if (doc.status === 'Verified') {
            return 'Verified';
        }

        // Rejected
        if (doc.status === 'Rejected') {

            if (
                doc.latestUploadedDate &&
                doc.reviewedDate &&
                new Date(doc.latestUploadedDate) > new Date(doc.reviewedDate)
            ) {
                return 'In Review';
            }

            return 'Rejected';
        }

        // Pending / Received
        if (doc.hasFiles) {
            return 'In Review';
        }

        return 'Pending';
    }

    getItemStatusClass(status) {

        switch (status) {
            case 'Verified':
                return 'gdc-item-status gdc-item-status-verified';

            case 'Rejected':
                return 'gdc-item-status gdc-item-status-rejected';

            case 'In Review':
                return 'gdc-item-status gdc-item-status-in-review';

            default:
                return 'gdc-item-status gdc-item-status-pending';
        }

    }

    // Reads the file into browser memory only — nothing is sent to Apex
    // here. The file sits in stagedFilesByItemId until Save is clicked.
    handleFileSelected(event) {

        const applicantChecklistId = event.target.dataset.itemId;
        const selectedFiles = Array.from(event.target.files || []);

        if (!selectedFiles.length) {
            return;
        }

        // TEMP diagnostic: confirm what was actually captured at the moment
        // of selection, before any async work happens. If this shows
        // MISSING, the bug is in the data-item-id binding itself. If this
        // shows a real Id, the bug is happening later (between staging and
        // Save).
        if (!applicantChecklistId) {

            this.showToast(
                'Error',
                `DEBUG: file input had no data-item-id at selection time. event.target.dataset=${JSON.stringify(event.target.dataset)}`,
                'error'
            );

            event.target.value = '';

            return;

        }

        this.showToast(
            'Staged (debug)',
            `Captured applicantChecklistId=${applicantChecklistId} for ${selectedFiles.map(f => f.name).join(', ')}`,
            'success'
        );

        const readFile = file => new Promise((resolve, reject) => {

            const reader = new FileReader();

            reader.onload = () => {

                const result = reader.result;
                const base64Data = result.substring(result.indexOf(',') + 1);

                resolve({
                    tempId: `staged-${Date.now()}-${tempIdCounter++}`,
                    fileName: file.name,
                    base64Data,
                    mimeType: file.type || getMimeType(file.name)
                });

            };

            reader.onerror = () => reject(reader.error);

            reader.readAsDataURL(file);

        });

        Promise.all(selectedFiles.map(readFile)).then(readResults => {

            const existing = this.stagedFilesByItemId[applicantChecklistId] || [];

            this.stagedFilesByItemId = {
                ...this.stagedFilesByItemId,
                [applicantChecklistId]: [...existing, ...readResults]
            };

            this.categories = this.mergeFiles(this.stripAttachments(this.categories), this.flattenSavedFiles(this.categories));

        }).catch(() => {

            this.showToast('Error', 'Could not read one or more selected files. Please try again.', 'error');

        });

        // Allow re-selecting the same file name again later.
        // eslint-disable-next-line no-param-reassign
        event.target.value = '';

    }

    // Pure client-side removal — nothing was ever saved, so there's nothing
    // to delete on the server.
    handleRemoveStaged(event) {

        const applicantChecklistId = event.currentTarget.dataset.itemId;
        const tempId = event.currentTarget.dataset.tempId;

        const existing = this.stagedFilesByItemId[applicantChecklistId] || [];

        this.stagedFilesByItemId = {
            ...this.stagedFilesByItemId,
            [applicantChecklistId]: existing.filter(f => f.tempId !== tempId)
        };

        this.categories = this.mergeFiles(this.stripAttachments(this.categories), this.flattenSavedFiles(this.categories));

    }

    // Helper: rebuild the raw items list + saved-files list from the
    // current categories tree, so mergeFiles can be re-run after a staging
    // change without a full server round-trip.
    stripAttachments(categories) {

        const items = [];

        categories.forEach(category => {
            category.mandatory.forEach(doc => items.push(this.toRawItem(doc)));
            category.anyOneGroups.forEach(group => group.documents.forEach(doc => items.push(this.toRawItem(doc))));
            category.optional.forEach(doc => items.push(this.toRawItem(doc)));
        });

        return this.groupIntoCategories(items);

    }

    toRawItem(doc) {
        return {
            applicantChecklistId: doc.applicantChecklistId,
            documentName: doc.documentName,
            category: doc.category,
            requirementRule: doc.requirementRule,
            groupNumber: doc.groupNumber,
            status: doc.status,
            remarks: doc.remarks,
            isLocked: doc.isLocked,
            reviewedDate: doc.reviewedDate,
            latestUploadedDate: doc.latestUploadedDate
        };
    }

    flattenSavedFiles(categories) {

        const files = [];

        const collect = doc => {
            (doc.files || []).forEach(f => files.push(f));
        };

        categories.forEach(category => {
            category.mandatory.forEach(collect);
            category.anyOneGroups.forEach(group => group.documents.forEach(collect));
            category.optional.forEach(collect);
        });

        return files;

    }

    async handleSave() {

        if (!this.hasStagedFiles) {
            return;
        }

        this.saving = true;

        const uploads = [];

        Object.keys(this.stagedFilesByItemId).forEach(applicantChecklistId => {

            (this.stagedFilesByItemId[applicantChecklistId] || []).forEach(file => {

                uploads.push({
                    applicantChecklistId,
                    fileName: file.fileName,
                    base64Data: file.base64Data
                });

            });

        });

        try {

            // TEMP diagnostic: confirm the payload is well-formed before
            // it even leaves the browser, to isolate whether a problem is
            // in this staging logic or somewhere between here and Apex.
            const badEntry = uploads.find(u => !u.applicantChecklistId || !u.fileName || !u.base64Data);

            if (badEntry) {
                throw new Error(
                    'DEBUG (client-side): malformed upload entry — ' +
                    `applicantChecklistId=${badEntry.applicantChecklistId || 'MISSING'}, ` +
                    `fileName=${badEntry.fileName || 'MISSING'}, ` +
                    `base64Data length=${badEntry.base64Data ? badEntry.base64Data.length : 0}`
                );
            }

console.log('UPLOADS = ' + JSON.stringify(uploads));
await saveStagedFiles({
    encodedId: this.encodedId,
    uploadsJson: JSON.stringify(uploads)
});

            this.stagedFilesByItemId = {};

            this.showToast('Saved', `${uploads.length} file(s) saved.`, 'success');

            await this.loadChecklist();

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');

        } finally {

            this.saving = false;

        }

    }

    async handleSubmit() {

        await this.loadChecklist();

        if (this.hasError) {
            return;
        }

        const missingDocs = [];
        const anyOneGroups = new Map();

        this.categories.forEach(category => {

            // Mandatory
            category.mandatory.forEach(doc => {

                if (!doc.hasFiles) {
                    missingDocs.push(`${doc.documentName} (Mandatory)`);
                }

            });

            // Any One
            category.anyOneGroups.forEach(group => {

                const uploaded = group.documents.some(d => d.hasFiles);

                if (!uploaded) {

                    anyOneGroups.set(
                        group.groupLabel,
                        group.documents.map(d => d.documentName)
                    );

                }

            });

        });

        if (missingDocs.length === 0 && anyOneGroups.size === 0) {

            this.verificationTitle = 'Verification Successful';

            if (this.allVerified) {

                this.verificationMessage =
                    'All your documents have been successfully verified.\n\n' +
                    'No further action is required from your side.';

            } else {

                this.verificationMessage =
                    'All mandatory documents have been uploaded.\n\n' +
                    'All "Choose Any One" requirements have been satisfied.\n\n' +
                    'Your documents are currently under review.';

            }

            this.verificationMissingDocs = [];

        } else {

            this.verificationTitle = 'Verification Incomplete';

            const list = [];

            missingDocs.forEach(d => list.push(d));

            anyOneGroups.forEach((docs) => {
                list.push('Upload any one of: ' + docs.join(' OR '));
            });

            this.verificationMessage = this.hasStagedFiles
                ? `The following documents are still required. You also have ${this.stagedFileCount} file(s) staged but not saved yet — click Save first.`
                : 'The following documents are still required:';

            this.verificationMissingDocs = list;

        }

        this.showVerificationPopup = true;

    }

    closeVerificationPopup() {
        this.showVerificationPopup = false;
    }

    // Staged file preview — bytes are already in browser memory, no Apex
    // call needed at all, so this is fast, but the decode is still async now.
    async handlePreviewStaged(event) {

        const applicantChecklistId = event.currentTarget.dataset.itemId;
        const tempId = event.currentTarget.dataset.tempId;

        const staged = (this.stagedFilesByItemId[applicantChecklistId] || []).find(f => f.tempId === tempId);

        if (!staged) {
            return;
        }

        this.previewModal = {
            open: true,
            loading: true,
            fileName: staged.fileName,
            mode: '',
            objectUrl: '',
            errorMessage: ''
        };

        try {

            const objectUrl = await base64ToObjectUrl(staged.base64Data, staged.mimeType);

            this.openPreviewModal(staged.fileName, getPreviewMode(staged.mimeType), objectUrl);

        } catch (error) {

    console.log(JSON.stringify(error));
    console.log(error);
            this.previewModal = {
                open: true,
                loading: false,
                fileName: staged.fileName,
                mode: '',
                objectUrl: '',
                errorMessage: this.getError(error)
            };

        }

    }

    // Saved file preview — fetches the actual bytes from Salesforce via
    // getFilePreviewData (reads ContentVersion.VersionData directly; see
    // the class-level comment on that method for context on why this
    // approach was chosen over ContentDistribution).
    async handlePreviewSaved(event) {

        const contentVersionId = event.currentTarget.dataset.contentVersionId;
        const fileName = event.currentTarget.dataset.fileName;

        this.previewModal = {
            open: true,
            loading: true,
            fileName,
            mode: '',
            objectUrl: '',
            errorMessage: ''
        };

        try {
            console.log('contentVersionId =', contentVersionId);
console.log('encodedId =', this.encodedId);
            const result = await getFilePreviewData({ encodedId: this.encodedId, contentVersionId });

            const mimeType = getMimeType(result.fileName);
            const objectUrl = await base64ToObjectUrl(result.base64Data, mimeType);

            this.previewModal = {
                open: true,
                loading: false,
                fileName: result.fileName,
                mode: getPreviewMode(mimeType),
                objectUrl,
                errorMessage: ''
            };

        } catch (error) {

                console.log(JSON.stringify(error));
    console.log(error);

            this.previewModal = {
                open: true,
                loading: false,
                fileName,
                mode: '',
                objectUrl: '',
                errorMessage: this.getError(error)
            };

        }

    }

    openPreviewModal(fileName, mode, objectUrl) {

        this.previewModal = {
            open: true,
            loading: false,
            fileName,
            mode,
            objectUrl,
            errorMessage: ''
        };

    }

    closePreview() {

        if (this.previewModal.objectUrl) {
            URL.revokeObjectURL(this.previewModal.objectUrl);
        }

        this.previewModal = {
            open: false,
            loading: false,
            fileName: '',
            mode: '',
            objectUrl: '',
            errorMessage: ''
        };

    }

    get previewIsImage() {
        return this.previewModal.mode === 'image';
    }

    get previewIsPdf() {
        return this.previewModal.mode === 'pdf';
    }

    get previewIsUnsupported() {
        return this.previewModal.mode === 'unsupported';
    }

    async handleDeleteFile(event) {

        const contentDocumentId = event.currentTarget.dataset.docId;
        const applicantChecklistId = event.currentTarget.dataset.itemId;
        const fileName = event.currentTarget.dataset.fileName || 'this file';

        // eslint-disable-next-line no-alert
        const confirmed = window.confirm(`Remove "${fileName}"? This cannot be undone.`);

        if (!confirmed) {
            return;
        }

        this.loading = true;

        try {

            await deleteChecklistFile({
                encodedId: this.encodedId,
                contentDocumentId,
                applicantChecklistId
            });

            this.showToast('Success', 'File removed.', 'success');

            await this.loadChecklist();

        } catch (error) {

            this.showToast('Error', this.getError(error), 'error');
            this.loading = false;

        }

    }

    showToast(title, message, variant) {

        this.banner = {
            visible: true,
            variant,
            text: `${title}: ${message}`
        };

        window.clearTimeout(this.bannerTimeoutId);

        // Errors stay until manually dismissed - this is often the only
        // place a failure is visible at all on this site, so it shouldn't
        // disappear before it's been read.
        if (variant !== 'error') {
            this.bannerTimeoutId = window.setTimeout(() => {
                this.banner = { ...this.banner, visible: false };
            }, 4000);
        }

    }

    dismissBanner() {
        window.clearTimeout(this.bannerTimeoutId);
        this.banner = { ...this.banner, visible: false };
    }

    get bannerClass() {
        return `gdc-banner gdc-banner-${this.banner.variant}`;
    }

    getError(error) {

        if (error?.body?.pageErrors?.length) {
            return error.body.pageErrors[0].message;
        }

        if (error?.body?.message) {
            return error.body.message;
        }

        if (error?.message) {
            return error.message;
        }

        return 'Something went wrong. Please try again.';

    }

}