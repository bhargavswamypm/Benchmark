import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord } from 'lightning/uiRecordApi';

import RECORDTYPE_DEV_NAME from '@salesforce/schema/Opportunity.RecordType.DeveloperName';

import OptionLibraryModal from 'c/optionLibraryModal';
import RouteLibraryModal from 'c/routeLibraryModal';

import getPackageOptions from '@salesforce/apex/PackageOptionController.getPackageOptions';
import savePackageOptions from '@salesforce/apex/PackageOptionController.savePackageOptions';
import saveOptionToLibrary from '@salesforce/apex/PackageOptionController.saveOptionToLibrary';

import getFlights from '@salesforce/apex/FlightDetailController.getFlights';
import saveFlights from '@salesforce/apex/FlightDetailController.saveFlights';
import saveRouteToLibrary from '@salesforce/apex/FlightDetailController.saveRouteToLibrary';

export default class PackageOptionBuilder extends LightningElement {
    _recordId; // Opportunity Id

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

    @wire(getRecord, { recordId: '$recordId', fields: [RECORDTYPE_DEV_NAME] })
    wiredOpportunity({ data }) {
        if (data) {
            this.recordTypeDevName = data.fields.RecordType.value?.fields.DeveloperName.value;
        }
    }
    recordTypeDevName;

    options = [];
    flights = [];
    isLoading = true;
    isSaving = false;

    // Duplication guards: track which localIds currently have an in-flight
    // "save to library" call so a double-click (or any repeat click before
    // the first request resolves) can't fire the insert twice.
    savingOptionToLibraryIds = new Set();
    savingRouteToLibraryIds = new Set();

    async loadAll() {
        this.isLoading = true;
        try {
            const [optionRecords, flightRecords] = await Promise.all([
                getPackageOptions({ opportunityId: this.recordId }),
                getFlights({ opportunityId: this.recordId })
            ]);
            this.options = optionRecords
                .map((o) => this.toLocalOption(o))
                .sort((a, b) => (a.displayOrder || 0) - (b.displayOrder || 0));
            this.flights = flightRecords
                .map((f) => this.toLocalFlight(f))
                .sort((a, b) => (a.sequence || 0) - (b.sequence || 0));
        } catch (e) {
            this.notify('Error loading package details', this.errorMessage(e), 'error');
        } finally {
            this.isLoading = false;
        }
    }

    toLocalOption(o) {
        return {
            localId: o.Id,
            optionLabel: o.Option_Label__c,
            occupancyType: o.Occupancy_Type__c,
            packageCost: o.Package_Cost__c,
            gstPercent: o.GST_Percent__c,
            displayOrder: o.Display_Order__c,
            isDeleted: false,
            isSaved: true,
            hotels: (o.Tour_Hotel_Detail__r || []).map((h) => ({
                localId: h.Id,
                destination: h.Destination__c,
                proposedHotel: h.Proposed_Hotel__c,
                noOfNights: h.No_Of_Nights__c,
                displayOrder: h.Display_Order__c,
                isDeleted: false
            }))
        };
    }

    toLocalFlight(f) {
        return {
            localId: f.Id,
            sector: f.Sector__c,
            fromCity: f.From_City__c,
            toCity: f.To_City__c,
            flightNumber: f.Flight_Number__c,
            departureDate: f.Departure_Date__c,
            departureTime: f.Departure_Time__c,
            arrivalDate: f.Arrival_Date__c,
            arrivalTime: f.Arrival_Time__c,
            sequence: f.Sequence__c,
            isDeleted: false
        };
    }

    // ---------- derived state ----------

    get visibleOptions() {
        return this.options
            .filter((o) => !o.isDeleted)
            .map((o) => ({
                ...o,
                hotels: o.hotels.filter((h) => !h.isDeleted),
                showNights: this.showNightsColumn,
                isSavingToLibrary: this.savingOptionToLibraryIds.has(o.localId)
            }));
    }

    get hasOptions() {
        return this.visibleOptions.length > 0;
    }

    get visibleFlights() {
        return this.flights
            .filter((f) => !f.isDeleted)
            .map((f) => ({
                ...f,
                isSavingRoute: this.savingRouteToLibraryIds.has(f.localId)
            }));
    }

    get hasFlights() {
        return this.visibleFlights.length > 0;
    }

    // Group Tour shows No. of Nights; FIT doesn't. MICE defaults to showing it too.
    get showNightsColumn() {
        return this.recordTypeDevName !== 'FIT';
    }

    // ---------- package option CRUD ----------

    handleAddBlankOption() {
        const visible = this.visibleOptions;
        const nextOrder = visible.length ? Math.max(...visible.map((o) => o.displayOrder || 0)) + 1 : 1;
        this.options = [
            ...this.options,
            {
                localId: this.genLocalId(),
                optionLabel: '',
                occupancyType: '',
                packageCost: null,
                gstPercent: 5,
                displayOrder: nextOrder,
                isDeleted: false,
                isSaved: false,
                hotels: []
            }
        ];
    }

    handleDeleteOption(event) {
        const optionId = event.currentTarget.dataset.optionId;
        if (optionId.startsWith('local_')) {
            this.options = this.options.filter((o) => o.localId !== optionId);
        } else {
            this.options = this.options.map((o) =>
                o.localId === optionId ? { ...o, isDeleted: true } : o
            );
        }
    }

    handleOptionFieldChange(event) {
        const optionId = event.currentTarget.dataset.optionId;
        const field = event.currentTarget.dataset.field;
        const value = event.target.value;
        this.options = this.options.map((o) => (o.localId === optionId ? { ...o, [field]: value } : o));
    }

    handleMoveOption(event) {
        const optionId = event.currentTarget.dataset.optionId;
        const direction = event.currentTarget.dataset.direction;

        const visible = this.options.filter((o) => !o.isDeleted);
        const deleted = this.options.filter((o) => o.isDeleted);

        const idx = visible.findIndex((o) => o.localId === optionId);
        const swapIdx = direction === 'up' ? idx - 1 : idx + 1;
        if (idx === -1 || swapIdx < 0 || swapIdx >= visible.length) {
            return;
        }

        const reordered = [...visible];
        [reordered[idx], reordered[swapIdx]] = [reordered[swapIdx], reordered[idx]];
        reordered.forEach((o, i) => {
            o.displayOrder = i + 1;
        });

        this.options = [...reordered, ...deleted];
    }

    async handleSaveOptionToLibrary(event) {
        const optionId = event.currentTarget.dataset.optionId;
        if (optionId.startsWith('local_')) {
            this.notify('Save first', 'Save this option before adding it to the library.', 'warning');
            return;
        }
        if (this.savingOptionToLibraryIds.has(optionId)) {
            return; // already in flight - guards against double-click duplication
        }
        this.savingOptionToLibraryIds = new Set([...this.savingOptionToLibraryIds, optionId]);
        try {
            const result = await saveOptionToLibrary({ packageOptionId: optionId });
            this.notify(
                result.wasCreated ? 'Saved to library' : 'Already in Library',
                result.wasCreated
                    ? 'This option is now available in the library for future proposals.'
                    : 'This option is already saved in your library - no need to add it again.',
                'success'
            );
        } catch (e) {
            this.notify('Failed to save to library', this.errorMessage(e), 'error');
        } finally {
            const updated = new Set(this.savingOptionToLibraryIds);
            updated.delete(optionId);
            this.savingOptionToLibraryIds = updated;
        }
    }

    // ---------- hotel row CRUD ----------

    handleAddBlankHotel(event) {
        const optionId = event.currentTarget.dataset.optionId;
        this.options = this.options.map((o) => {
            if (o.localId !== optionId) {
                return o;
            }
            const active = o.hotels.filter((h) => !h.isDeleted);
            const nextOrder = active.length ? Math.max(...active.map((h) => h.displayOrder || 0)) + 1 : 1;
            return {
                ...o,
                hotels: [
                    ...o.hotels,
                    {
                        localId: this.genLocalId(),
                        destination: '',
                        proposedHotel: '',
                        noOfNights: null,
                        displayOrder: nextOrder,
                        isDeleted: false
                    }
                ]
            };
        });
    }

    handleHotelFieldChange(event) {
        const optionId = event.currentTarget.dataset.optionId;
        const hotelId = event.currentTarget.dataset.hotelId;
        const field = event.currentTarget.dataset.field;
        const value = event.target.value;
        this.options = this.options.map((o) => {
            if (o.localId !== optionId) {
                return o;
            }
            return {
                ...o,
                hotels: o.hotels.map((h) => (h.localId === hotelId ? { ...h, [field]: value } : h))
            };
        });
    }

    handleDeleteHotel(event) {
        const optionId = event.currentTarget.dataset.optionId;
        const hotelId = event.currentTarget.dataset.hotelId;
        this.options = this.options.map((o) => {
            if (o.localId !== optionId) {
                return o;
            }
            if (hotelId.startsWith('local_')) {
                return { ...o, hotels: o.hotels.filter((h) => h.localId !== hotelId) };
            }
            return {
                ...o,
                hotels: o.hotels.map((h) => (h.localId === hotelId ? { ...h, isDeleted: true } : h))
            };
        });
    }

    // ---------- library: package option templates ----------

    async handleOpenOptionLibraryModal() {
        const chosen = await OptionLibraryModal.open({
            size: 'medium'
        });
        if (chosen && chosen.length) {
            this.addOptionsFromTemplates(chosen);
        }
    }

    addOptionsFromTemplates(chosen) {
        const visible = this.visibleOptions;
        let nextOrder = visible.length ? Math.max(...visible.map((o) => o.displayOrder || 0)) + 1 : 1;

        const newOptions = chosen.map((tpl) => {
            const option = {
                localId: this.genLocalId(),
                optionLabel: tpl.Option_Label__c,
                occupancyType: tpl.Occupancy_Type__c,
                packageCost: tpl.Package_Cost__c,
                gstPercent: tpl.GST_Percent__c,
                displayOrder: nextOrder,
                isDeleted: false,
                isSaved: false,
                hotels: (tpl.Package_Library_Hotel__r || []).map((h) => ({
                    localId: this.genLocalId(),
                    destination: h.Destination__c,
                    proposedHotel: h.Proposed_Hotel__c,
                    noOfNights: h.No_Of_Nights__c,
                    displayOrder: h.Display_Order__c,
                    isDeleted: false
                }))
            };
            nextOrder += 1;
            return option;
        });

        this.options = [...this.options, ...newOptions];
        this.notify('Options added', `${newOptions.length} option(s) added from library`, 'success');
    }

    // ---------- flight CRUD ----------

    handleAddBlankFlight() {
        const visible = this.visibleFlights;
        const nextSeq = visible.length ? Math.max(...visible.map((f) => f.sequence || 0)) + 10 : 10;
        this.flights = [
            ...this.flights,
            {
                localId: this.genLocalId(),
                sector: '',
                fromCity: '',
                toCity: '',
                flightNumber: '',
                departureDate: null,
                departureTime: '',
                arrivalDate: null,
                arrivalTime: '',
                sequence: nextSeq,
                isDeleted: false
            }
        ];
    }

    handleFlightFieldChange(event) {
        const flightId = event.currentTarget.dataset.flightId;
        const field = event.currentTarget.dataset.field;
        const value = event.target.value;
        this.flights = this.flights.map((f) => (f.localId === flightId ? { ...f, [field]: value } : f));
    }

    handleDeleteFlight(event) {
        const flightId = event.currentTarget.dataset.flightId;
        if (flightId.startsWith('local_')) {
            this.flights = this.flights.filter((f) => f.localId !== flightId);
        } else {
            this.flights = this.flights.map((f) =>
                f.localId === flightId ? { ...f, isDeleted: true } : f
            );
        }
    }

    handleMoveFlight(event) {
        const flightId = event.currentTarget.dataset.flightId;
        const direction = event.currentTarget.dataset.direction;

        const visible = this.flights.filter((f) => !f.isDeleted);
        const deleted = this.flights.filter((f) => f.isDeleted);

        const idx = visible.findIndex((f) => f.localId === flightId);
        const swapIdx = direction === 'up' ? idx - 1 : idx + 1;
        if (idx === -1 || swapIdx < 0 || swapIdx >= visible.length) {
            return;
        }

        const reordered = [...visible];
        [reordered[idx], reordered[swapIdx]] = [reordered[swapIdx], reordered[idx]];
        reordered.forEach((f, i) => {
            f.sequence = (i + 1) * 10;
        });

        this.flights = [...reordered, ...deleted];
    }

    async handleSaveRouteToLibrary(event) {
        const flightId = event.currentTarget.dataset.flightId;
        if (flightId.startsWith('local_')) {
            this.notify('Save first', 'Save this flight leg before adding its route to the library.', 'warning');
            return;
        }
        if (this.savingRouteToLibraryIds.has(flightId)) {
            return; // already in flight - guards against double-click duplication
        }
        this.savingRouteToLibraryIds = new Set([...this.savingRouteToLibraryIds, flightId]);
        try {
            const result = await saveRouteToLibrary({ flightDetailId: flightId });
            this.notify(
                result.wasCreated ? 'Route saved' : 'Already in Library',
                result.wasCreated
                    ? 'This route is now available in the library.'
                    : 'This route is already saved in your library - no need to add it again.',
                'success'
            );
        } catch (e) {
            this.notify('Failed to save route', this.errorMessage(e), 'error');
        } finally {
            const updated = new Set(this.savingRouteToLibraryIds);
            updated.delete(flightId);
            this.savingRouteToLibraryIds = updated;
        }
    }

    // ---------- library: flight routes ----------

    async handleOpenRouteLibraryModal() {
        const chosen = await RouteLibraryModal.open({
            size: 'medium'
        });
        if (chosen && chosen.length) {
            this.addRoutesFromTemplates(chosen);
        }
    }

    addRoutesFromTemplates(chosen) {
        const visible = this.visibleFlights;
        let nextSeq = visible.length ? Math.max(...visible.map((f) => f.sequence || 0)) + 10 : 10;

        const newFlights = chosen.map((route) => {
            const flight = {
                localId: this.genLocalId(),
                sector: route.Sector__c,
                fromCity: route.From_City__c,
                toCity: route.To_City__c,
                flightNumber: route.Flight_Number__c,
                departureDate: null,
                departureTime: '',
                arrivalDate: null,
                arrivalTime: '',
                sequence: nextSeq,
                isDeleted: false
            };
            nextSeq += 10;
            return flight;
        });

        this.flights = [...this.flights, ...newFlights];
        this.notify('Routes added', `${newFlights.length} route(s) added - fill in dates and times.`, 'success');
    }

    // ---------- save ----------

    async handleSave() {
        this.isSaving = true;
        try {
            const optionsPayload = this.options.map((o) => ({
                localId: o.localId,
                optionLabel: o.optionLabel,
                occupancyType: o.occupancyType,
                packageCost: o.packageCost,
                gstPercent: o.gstPercent,
                displayOrder: o.displayOrder,
                isDeleted: !!o.isDeleted,
                hotels: o.hotels.map((h) => ({
                    localId: h.localId,
                    destination: h.destination,
                    proposedHotel: h.proposedHotel,
                    noOfNights: h.noOfNights,
                    displayOrder: h.displayOrder,
                    isDeleted: !!h.isDeleted
                }))
            }));

            const flightsPayload = this.flights.map((f) => ({
                localId: f.localId,
                sector: f.sector,
                fromCity: f.fromCity,
                toCity: f.toCity,
                flightNumber: f.flightNumber,
                departureDate: f.departureDate,
                departureTime: f.departureTime,
                arrivalDate: f.arrivalDate,
                arrivalTime: f.arrivalTime,
                sequence: f.sequence,
                isDeleted: !!f.isDeleted
            }));

            await Promise.all([
                savePackageOptions({ opportunityId: this.recordId, optionsJson: JSON.stringify(optionsPayload) }),
                saveFlights({ opportunityId: this.recordId, flightsJson: JSON.stringify(flightsPayload) })
            ]);

            this.notify('Saved', 'Package details saved successfully', 'success');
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