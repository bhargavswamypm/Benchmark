import LightningModal from 'lightning/modal';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import searchOptionTemplates from '@salesforce/apex/PackageLibraryController.searchOptionTemplates';

export default class OptionLibraryModal extends LightningModal {
    searchTerm = '';
    results = [];
    selectedIds = [];
    addedItems = []; // accumulates across multiple searches/adds until Done
    isSearching = false;
    _timer;

    connectedCallback() {
        this.runSearch();
    }

    get resultsWithSelection() {
        return this.results.map((o) => ({
            ...o,
            isSelected: this.selectedIds.includes(o.Id),
            alreadyAdded: this.addedItems.some((a) => a.Id === o.Id)
        }));
    }

    get hasResults() {
        return this.results.length > 0;
    }

    get addSelectedLabel() {
        return `Add Selected (${this.selectedIds.length})`;
    }

    get noneSelected() {
        return this.selectedIds.length === 0;
    }

    get doneLabel() {
        return `Done (${this.addedItems.length} added)`;
    }

    handleSearchInput(event) {
        this.searchTerm = event.target.value;
        window.clearTimeout(this._timer);
        this._timer = setTimeout(() => this.runSearch(), 300);
    }

    async runSearch() {
        this.isSearching = true;
        try {
            this.results = await searchOptionTemplates({ searchTerm: this.searchTerm });
        } catch (e) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Library search failed',
                    message: this.errorMessage(e),
                    variant: 'error'
                })
            );
        } finally {
            this.isSearching = false;
        }
    }

    handleToggleSelect(event) {
        const id = event.currentTarget.dataset.optId;
        const checked = event.target.checked;
        this.selectedIds = checked
            ? [...this.selectedIds, id]
            : this.selectedIds.filter((x) => x !== id);
    }

    handleAddSelected() {
        const chosen = this.results.filter(
            (o) => this.selectedIds.includes(o.Id) && !this.addedItems.some((a) => a.Id === o.Id)
        );
        if (!chosen.length) {
            return;
        }
        this.addedItems = [...this.addedItems, ...chosen];
        this.selectedIds = [];
        // Deliberately stays open - lets the rep keep searching and adding
        // more without losing their place. Modal chrome/backdrop is handled
        // correctly by LightningModal, so this no longer causes the
        // stuck-blur / redirect bugs the old hand-rolled modal had.
    }

    handleDone() {
        this.close(this.addedItems);
    }

    handleCancel() {
        this.close(null);
    }

    errorMessage(e) {
        if (e && e.body && e.body.message) {
            return e.body.message;
        }
        return (e && e.message) || 'Unknown error';
    }
}