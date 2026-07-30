import LightningModal from 'lightning/modal';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import searchFlightRoutes from '@salesforce/apex/FlightDetailController.searchFlightRoutes';

export default class RouteLibraryModal extends LightningModal {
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
        return this.results.map((r) => ({
            ...r,
            isSelected: this.selectedIds.includes(r.Id),
            alreadyAdded: this.addedItems.some((a) => a.Id === r.Id)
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
            this.results = await searchFlightRoutes({ searchTerm: this.searchTerm });
        } catch (e) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Route search failed',
                    message: this.errorMessage(e),
                    variant: 'error'
                })
            );
        } finally {
            this.isSearching = false;
        }
    }

    handleToggleSelect(event) {
        const id = event.currentTarget.dataset.routeId;
        const checked = event.target.checked;
        this.selectedIds = checked
            ? [...this.selectedIds, id]
            : this.selectedIds.filter((x) => x !== id);
    }

    handleAddSelected() {
        const chosen = this.results.filter(
            (r) => this.selectedIds.includes(r.Id) && !this.addedItems.some((a) => a.Id === r.Id)
        );
        if (!chosen.length) {
            return;
        }
        this.addedItems = [...this.addedItems, ...chosen];
        this.selectedIds = [];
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