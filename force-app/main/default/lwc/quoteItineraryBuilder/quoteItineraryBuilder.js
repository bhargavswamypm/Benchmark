import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import getItinerary from '@salesforce/apex/QuoteItineraryController.getItinerary';
import saveItinerary from '@salesforce/apex/QuoteItineraryController.saveItinerary';
import getDetectedDestinations from '@salesforce/apex/ItineraryLibraryController.getDetectedDestinations';
import searchDayTemplates from '@salesforce/apex/ItineraryLibraryController.searchDayTemplates';
import searchActivities from '@salesforce/apex/ItineraryLibraryController.searchActivities';

const MEAL_OPTIONS = [
    { label: 'Breakfast', value: 'Breakfast' },
    { label: 'Lunch', value: 'Lunch' },
    { label: 'Dinner', value: 'Dinner' },
    { label: 'Brunch', value: 'Brunch' }
];

export default class QuoteItineraryBuilder extends LightningElement {
    _recordId; // Quote Id

    @api
    set recordId(value) {
        const changed = value && value !== this._recordId;
        this._recordId = value;
        if (changed) {
            this.loadAll();
        }
    }
    get recordId() {
        return this._recordId;
    }

    days = [];
    detectedCountries = [];
    detectedCities = [];
    isLoading = true;
    isSaving = false;
    mealOptions = MEAL_OPTIONS;

    showTemplateModal = false;
    templateResults = [];
    templateSearchTerm = '';
    selectedTemplateIds = [];

    showActivitySearch = false;
    activityResults = [];
    activitySearchTerm = '';
    activityTargetDayId = null;
    selectedActivityIds = [];

    _dragDayId = null;
    _dragActId = null;

    _templateTimer;
    _activityTimer;

    async loadAll() {
        this.isLoading = true;
        try {
            const [itinerary, detected] = await Promise.all([
                getItinerary({ quoteId: this.recordId }),
                getDetectedDestinations({ quoteId: this.recordId })
            ]);
            this.days = itinerary
                .map((d) => this.toLocalDay(d))
                .sort((a, b) => (a.dayNumber || 0) - (b.dayNumber || 0));
            this.detectedCountries = detected.countries || [];
            this.detectedCities = detected.cities || [];
        } catch (e) {
            this.notify('Error loading itinerary', this.errorMessage(e), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    toLocalDay(d) {
        return {
            name: d.Title__c,
            localId: d.Id,
            dayNumber: d.Day_Number__c,
            dayDate: d.Day_Date__c,
            title: d.Title__c,
            meals: d.Meals__c ? d.Meals__c.split(';') : [],
            overnightLocation: d.Overnight_Location__c,
            notes: d.Notes__c,
            isDeleted: false,
            activities: (d.Quote_Itinerary_Activity__r || []).map((a) => ({
                name: a.Activity_Description__c,
                localId: a.Id,
                sequence: a.Sequence__c,
                description: a.Activity_Description__c,
                isDeleted: false
            }))
        };
    }

    // ---------- derived state for the template ----------

    get visibleDays() {
        return this.days
            .filter((d) => !d.isDeleted)
            .map((d) => ({ ...d, activities: d.activities.filter((a) => !a.isDeleted) }));
    }

    get hasDays() {
        return this.visibleDays.length > 0;
    }

    get templateResultsWithSelection() {
        return this.templateResults.map((t) => ({
            ...t,
            isSelected: this.selectedTemplateIds.includes(t.Id)
        }));
    }

    get activityResultsWithSelection() {
        return this.activityResults.map((a) => ({
            ...a,
            isSelected: this.selectedActivityIds.includes(a.Id)
        }));
    }

    get addSelectedTemplatesLabel() {
        return `Add Selected (${this.selectedTemplateIds.length})`;
    }

    get addSelectedActivitiesLabel() {
        return `Add Selected (${this.selectedActivityIds.length})`;
    }

    get noTemplatesSelected() {
        return this.selectedTemplateIds.length === 0;
    }

    get noActivitiesSelected() {
        return this.selectedActivityIds.length === 0;
    }

    // ---------- day CRUD ----------

    handleAddBlankDay() {
        const visible = this.visibleDays;
        const nextNum = visible.length ? Math.max(...visible.map((d) => d.dayNumber || 0)) + 1 : 1;
        this.days = [
            ...this.days,
            {
                localId: this.genLocalId(),
                dayNumber: nextNum,
                dayDate: null,
                title: '',
                meals: [],
                overnightLocation: '',
                notes: '',
                isDeleted: false,
                activities: []
            }
        ];
    }

    handleDeleteDay(event) {
        const dayId = event.currentTarget.dataset.dayId;
        if (dayId.startsWith('local_')) {
            this.days = this.days.filter((d) => d.localId !== dayId);
        } else {
            this.days = this.days.map((d) => (d.localId === dayId ? { ...d, isDeleted: true } : d));
        }
    }

    handleDayFieldChange(event) {
        const dayId = event.currentTarget.dataset.dayId;
        const field = event.currentTarget.dataset.field;
        const value = event.target.value;
        this.days = this.days.map((d) => (d.localId === dayId ? { ...d, [field]: value } : d));
    }

    handleMealsChange(event) {
        const dayId = event.currentTarget.dataset.dayId;
        const value = event.detail.value;
        this.days = this.days.map((d) => (d.localId === dayId ? { ...d, meals: value } : d));
    }

    handleMoveDay(event) {
        const dayId = event.currentTarget.dataset.dayId;
        const direction = event.currentTarget.dataset.direction;

        const visible = this.days.filter((d) => !d.isDeleted);
        const deleted = this.days.filter((d) => d.isDeleted);

        const idx = visible.findIndex((d) => d.localId === dayId);
        const swapIdx = direction === 'up' ? idx - 1 : idx + 1;
        if (idx === -1 || swapIdx < 0 || swapIdx >= visible.length) {
            return;
        }

        const reordered = [...visible];
        [reordered[idx], reordered[swapIdx]] = [reordered[swapIdx], reordered[idx]];
        reordered.forEach((d, i) => {
            d.dayNumber = i + 1;
        });

        this.days = [...reordered, ...deleted];
    }

    // ---------- activity CRUD ----------

    handleAddBlankActivity(event) {
        const dayId = event.currentTarget.dataset.dayId;
        this.days = this.days.map((d) => {
            if (d.localId !== dayId) {
                return d;
            }
            const active = d.activities.filter((a) => !a.isDeleted);
            const nextSeq = active.length ? Math.max(...active.map((a) => a.sequence || 0)) + 10 : 10;
            return {
                ...d,
                activities: [
                    ...d.activities,
                    { localId: this.genLocalId(), sequence: nextSeq, description: '', isDeleted: false }
                ]
            };
        });
    }

    handleActivityTextChange(event) {
        const dayId = event.currentTarget.dataset.dayId;
        const actId = event.currentTarget.dataset.actId;
        const value = event.target.value;
        this.days = this.days.map((d) => {
            if (d.localId !== dayId) {
                return d;
            }
            return {
                ...d,
                activities: d.activities.map((a) => (a.localId === actId ? { ...a, description: value } : a))
            };
        });
    }

    handleDeleteActivity(event) {
        const dayId = event.currentTarget.dataset.dayId;
        const actId = event.currentTarget.dataset.actId;
        this.days = this.days.map((d) => {
            if (d.localId !== dayId) {
                return d;
            }
            if (actId.startsWith('local_')) {
                return { ...d, activities: d.activities.filter((a) => a.localId !== actId) };
            }
            return {
                ...d,
                activities: d.activities.map((a) => (a.localId === actId ? { ...a, isDeleted: true } : a))
            };
        });
    }

    handleMoveActivity(event) {
        const dayId = event.currentTarget.dataset.dayId;
        const actId = event.currentTarget.dataset.actId;
        const direction = event.currentTarget.dataset.direction;

        this.days = this.days.map((d) => {
            if (d.localId !== dayId) {
                return d;
            }
            const active = d.activities.filter((a) => !a.isDeleted);
            const deleted = d.activities.filter((a) => a.isDeleted);

            const idx = active.findIndex((a) => a.localId === actId);
            const swapIdx = direction === 'up' ? idx - 1 : idx + 1;
            if (idx === -1 || swapIdx < 0 || swapIdx >= active.length) {
                return d;
            }

            const reordered = [...active];
            [reordered[idx], reordered[swapIdx]] = [reordered[swapIdx], reordered[idx]];
            reordered.forEach((a, i) => {
                a.sequence = (i + 1) * 10;
            });

            return { ...d, activities: [...reordered, ...deleted] };
        });
    }

    // Drag-and-drop reorder for activities (desktop/mouse only - native HTML5
    // drag events don't fire from touch gestures, which is why the up/down
    // arrow buttons above are kept as a mobile-friendly fallback rather than
    // removed outright).

    handleActivityDragStart(event) {
        this._dragDayId = event.currentTarget.dataset.dayId;
        this._dragActId = event.currentTarget.dataset.actId;
        event.dataTransfer.effectAllowed = 'move';
        // Firefox requires setData to be called for drag to initiate at all.
        event.dataTransfer.setData('text/plain', this._dragActId);
        event.currentTarget.classList.add('dragging');
    }

    handleActivityDragOver(event) {
        event.preventDefault(); // required to allow a drop to fire on this element
        event.dataTransfer.dropEffect = 'move';
    }

    handleActivityDrop(event) {
        event.preventDefault();
        const dayId = event.currentTarget.dataset.dayId;
        const targetActId = event.currentTarget.dataset.actId;

        if (!this._dragActId || dayId !== this._dragDayId || targetActId === this._dragActId) {
            return; // no-op: dropped outside a valid target, or on itself
        }

        this.days = this.days.map((d) => {
            if (d.localId !== dayId) {
                return d;
            }
            const active = d.activities.filter((a) => !a.isDeleted);
            const deleted = d.activities.filter((a) => a.isDeleted);

            const fromIdx = active.findIndex((a) => a.localId === this._dragActId);
            const toIdx = active.findIndex((a) => a.localId === targetActId);
            if (fromIdx === -1 || toIdx === -1) {
                return d;
            }

            const reordered = [...active];
            const [moved] = reordered.splice(fromIdx, 1);
            reordered.splice(toIdx, 0, moved);
            reordered.forEach((a, i) => {
                a.sequence = (i + 1) * 10;
            });

            return { ...d, activities: [...reordered, ...deleted] };
        });
    }

    handleActivityDragEnd(event) {
        event.currentTarget.classList.remove('dragging');
        this._dragDayId = null;
        this._dragActId = null;
    }

    // ---------- library: day templates ----------

    async handleOpenTemplateModal() {
        this.showTemplateModal = true;
        this.templateSearchTerm = '';
        this.selectedTemplateIds = [];
        await this.runTemplateSearch();
    }

    closeTemplateModal() {
        this.showTemplateModal = false;
        this.selectedTemplateIds = [];
    }

    handleTemplateSearchInput(event) {
        this.templateSearchTerm = event.target.value;
        window.clearTimeout(this._templateTimer);
        this._templateTimer = setTimeout(() => this.runTemplateSearch(), 300);
    }

    async runTemplateSearch() {
        try {
            this.templateResults = await searchDayTemplates({
                countries: this.detectedCountries,
                searchTerm: this.templateSearchTerm
            });
        } catch (e) {
            this.notify('Template search failed', this.errorMessage(e), 'error');
        }
    }

    handleToggleTemplateSelect(event) {
        const id = event.currentTarget.dataset.tplId;
        const checked = event.target.checked;
        this.selectedTemplateIds = checked
            ? [...this.selectedTemplateIds, id]
            : this.selectedTemplateIds.filter((x) => x !== id);
    }

    handleAddSelectedTemplates() {
        const chosen = this.templateResults.filter((t) => this.selectedTemplateIds.includes(t.Id));
        if (!chosen.length) {
            return;
        }

        const visible = this.visibleDays;
        let nextNum = visible.length ? Math.max(...visible.map((d) => d.dayNumber || 0)) + 1 : 1;

        const newDays = chosen.map((tpl) => {
            const day = {
                name: tpl.Title__c,
                localId: this.genLocalId(),
                dayNumber: nextNum,
                dayDate: null,
                title: tpl.Title__c,
                meals: tpl.Default_Meals__c ? tpl.Default_Meals__c.split(';') : [],
                overnightLocation: tpl.Default_Overnight_Location__c,
                notes: tpl.Notes__c,
                isDeleted: false,
                activities: (tpl.Itinerary_Library_Activity__r || []).map((a) => ({
                    name : a.Activity_Description__c,
                    localId: this.genLocalId(),
                    sequence: a.Sequence__c,
                    description: a.Activity_Description__c,
                    isDeleted: false
                }))
            };
            nextNum += 1;
            return day;
        });

        this.days = [...this.days, ...newDays];
        this.selectedTemplateIds = [];
        this.notify('Days added', `${newDays.length} day(s) added from library`, 'success');
        // Popup stays open deliberately - lets a rep keep searching and adding
        // more without losing their place, unlike the old add-and-close flow.
    }

    // ---------- library: single activity search ----------

    handleOpenActivitySearch(event) {
        this.activityTargetDayId = event.currentTarget.dataset.dayId;
        this.activitySearchTerm = '';
        this.activityResults = [];
        this.selectedActivityIds = [];
        this.showActivitySearch = true;
    }

    closeActivitySearch() {
        this.showActivitySearch = false;
        this.activityTargetDayId = null;
        this.selectedActivityIds = [];
    }

    handleActivitySearchInput(event) {
        this.activitySearchTerm = event.target.value;
        window.clearTimeout(this._activityTimer);
        this._activityTimer = setTimeout(async () => {
            if (!this.activitySearchTerm) {
                this.activityResults = [];
                return;
            }
            try {
                this.activityResults = await searchActivities({
                    countries: this.detectedCountries,
                    searchTerm: this.activitySearchTerm
                });
            } catch (e) {
                this.notify('Activity search failed', this.errorMessage(e), 'error');
            }
        }, 300);
    }

    handleToggleActivitySelect(event) {
        const id = event.currentTarget.dataset.actId;
        const checked = event.target.checked;
        this.selectedActivityIds = checked
            ? [...this.selectedActivityIds, id]
            : this.selectedActivityIds.filter((x) => x !== id);
    }

    handleAddSelectedActivities() {
        const chosen = this.activityResults.filter((a) => this.selectedActivityIds.includes(a.Id));
        if (!chosen.length) {
            return;
        }
        const dayId = this.activityTargetDayId;

        this.days = this.days.map((d) => {
            if (d.localId !== dayId) {
                return d;
            }
            const active = d.activities.filter((a) => !a.isDeleted);
            let nextSeq = active.length ? Math.max(...active.map((a) => a.sequence || 0)) + 10 : 10;

            const newActs = chosen.map((c) => {
                const act = {
                    localId: this.genLocalId(),
                    sequence: nextSeq,
                    description: c.Activity_Description__c,
                    isDeleted: false
                };
                nextSeq += 10;
                return act;
            });

            return { ...d, activities: [...d.activities, ...newActs] };
        });

        this.selectedActivityIds = [];
        this.notify('Activities added', `${chosen.length} activity(ies) added`, 'success');
        // Popup stays open so a rep can keep picking more for the same day.
    }

    // ---------- save ----------

    async handleSave() {
        this.isSaving = true;
        try {
            const payload = this.days.map((d) => ({
                name:d.title,
                localId: d.localId,
                dayNumber: d.dayNumber,
                dayDate: d.dayDate,
                title: d.title,
                meals: d.meals,
                overnightLocation: d.overnightLocation,
                notes: d.notes,
                isDeleted: !!d.isDeleted,
                activities: d.activities.map((a) => ({
                    name:a.description,
                    localId: a.localId,
                    sequence: a.sequence,
                    description: a.description,
                    isDeleted: !!a.isDeleted
                }))
            }));

            await saveItinerary({ quoteId: this.recordId, daysJson: JSON.stringify(payload) });
            this.notify('Saved', 'Itinerary saved successfully', 'success');
            await this.loadAll(); // repaint with real Ids so local_ temp ids are gone
        } catch (e) {
            this.notify('Save failed', this.errorMessage(e), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    // ---------- helpers ----------

    genLocalId() {
        return 'local_' + Date.now() + '_' + Math.random().toString(36).slice(2, 8);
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