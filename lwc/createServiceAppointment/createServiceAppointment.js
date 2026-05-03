import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import createPatientAppointment from '@salesforce/apex/OncoAppointmentController.createPatientAppointment';
import getAvailableSlots from '@salesforce/apex/OncoAppointmentController.getAvailableSlots';
import searchDoctorContacts from '@salesforce/apex/OncoAppointmentController.searchDoctorContacts';

const SEARCH_DELAY_MS = 250;
const SLOT_DURATION_MINUTES = 30;

const formatDoctorLabel = (name) => {
    const trimmed = (name || '').trim();
    if (!trimmed) {
        return '';
    }

    return /^dr\.?\s/i.test(trimmed) ? trimmed : `Dr. ${trimmed}`;
};

export default class CreateServiceAppointment extends LightningElement {
    @api patientRecordId = '';
    @api lockDoctorSelection = false;

    _defaultDoctorId = '';
    _defaultDoctorName = '';
    _defaultAccountId = '';
    _defaultAccountName = '';

    @track form = {
        date: '',
        description: '',
        doctorQuery: '',
        selectedSlotStartGmt: ''
    };
    @track doctorOptions = [];
    @track availableSlots = [];
    @track errorMessage = '';
    @track isReady = true;
    @track isSaving = false;
    @track isSearchingDoctors = false;
    @track isLoadingSlots = false;
    @track showDoctorMenu = false;

    selectedDoctorId = '';
    selectedDoctorName = '';
    selectedAccountId = '';
    selectedAccountName = '';
    doctorSearchPerformed = false;
    slotSearchPerformed = false;
    doctorSearchTimer;
    doctorSearchSequence = 0;
    slotSearchSequence = 0;

    @api
    set defaultDoctorId(value) {
        this._defaultDoctorId = value || '';
        this.applyPresetDoctorSelection();
    }

    get defaultDoctorId() {
        return this._defaultDoctorId;
    }

    @api
    set defaultDoctorName(value) {
        this._defaultDoctorName = value || '';
        this.applyPresetDoctorSelection();
    }

    get defaultDoctorName() {
        return this._defaultDoctorName;
    }

    @api
    set defaultAccountId(value) {
        this._defaultAccountId = value || '';
        this.applyPresetDoctorSelection();
    }

    get defaultAccountId() {
        return this._defaultAccountId;
    }

    @api
    set defaultAccountName(value) {
        this._defaultAccountName = value || '';
        this.applyPresetDoctorSelection();
    }

    get defaultAccountName() {
        return this._defaultAccountName;
    }

    connectedCallback() {
        this.applyPresetDoctorSelection();
    }

    get hasDoctorOptions() {
        return this.doctorOptions.length > 0;
    }

    get showNoDoctorResults() {
        return this.showDoctorMenu
            && this.doctorSearchPerformed
            && !this.isSearchingDoctors
            && !this.hasDoctorOptions;
    }

    get hasSelectedDoctor() {
        return !!this.selectedDoctorId;
    }

    get hasAvailableSlots() {
        return this.availableSlots.length > 0;
    }

    get showNoSlotsMessage() {
        return this.hasSelectedDoctor
            && !!this.form.date
            && this.slotSearchPerformed
            && !this.isLoadingSlots
            && !this.hasAvailableSlots;
    }

    get slotOptions() {
        return this.availableSlots.map((slot) => ({
            label: slot.label,
            value: slot.startTimeGmt
        }));
    }

    get durationDisplayValue() {
        return `${SLOT_DURATION_MINUTES} minutes`;
    }

    get isDoctorSelectionLocked() {
        return this.lockDoctorSelection === true || this.lockDoctorSelection === 'true';
    }

    get formTitle() {
        return this.isDoctorSelectionLocked
            ? 'Book with this doctor'
            : 'Book a new appointment';
    }

    get formCopy() {
        return this.isDoctorSelectionLocked
            ? 'Choose a visit date and one open 30-minute slot. The doctor and hospital are already selected for this booking.'
            : 'Choose a date, time, and doctor. The hospital is filled automatically from the doctor you pick.';
    }

    get providerPanelTitle() {
        return this.isDoctorSelectionLocked ? 'Selected doctor' : 'Choose your doctor';
    }

    get providerPanelTip() {
        return this.isDoctorSelectionLocked
            ? 'Doctor and hospital are locked for this booking flow.'
            : 'The hospital is linked automatically.';
    }

    get showDoctorLookup() {
        return !this.isDoctorSelectionLocked;
    }

    get doctorDisplayValue() {
        return this.selectedDoctorName || 'Choose a doctor first';
    }

    get doctorHelpText() {
        return this.selectedDoctorName
            ? 'This doctor was preselected from the Locate Doctor directory.'
            : 'Choose a doctor first to continue.';
    }

    get doctorStateClass() {
        return `readonly-field ${this.selectedDoctorName ? 'is-filled' : 'is-empty'}`;
    }

    get accountDisplayValue() {
        return this.selectedAccountName || 'Auto-filled after doctor selection';
    }

    get accountHelpText() {
        if (this.isDoctorSelectionLocked) {
            return this.selectedAccountName
                ? 'The hospital is fixed to the doctor you selected from the directory.'
                : 'Hospital details are unavailable for this doctor.';
        }

        return this.selectedAccountName
            ? 'Hospital is locked to the doctor you selected.'
            : 'Choose a doctor first to auto-fill the hospital.';
    }

    get accountStateClass() {
        return `readonly-field ${this.selectedAccountName ? 'is-filled' : 'is-empty'}`;
    }

    get slotPickerDisabled() {
        return this.isSaving || this.isLoadingSlots || !this.hasSelectedDoctor || !this.form.date;
    }

    applyPresetDoctorSelection() {
        if (!this.isDoctorSelectionLocked || !this._defaultDoctorId) {
            return;
        }

        const formattedDoctorName = formatDoctorLabel(this._defaultDoctorName);
        const doctorChanged =
            this.selectedDoctorId !== this._defaultDoctorId ||
            this.selectedDoctorName !== formattedDoctorName ||
            this.selectedAccountId !== this._defaultAccountId ||
            this.selectedAccountName !== this._defaultAccountName;

        this.selectedDoctorId = this._defaultDoctorId;
        this.selectedDoctorName = formattedDoctorName;
        this.selectedAccountId = this._defaultAccountId;
        this.selectedAccountName = this._defaultAccountName;
        this.showDoctorMenu = false;
        this.doctorOptions = [];

        this.form = {
            ...this.form,
            doctorQuery: formattedDoctorName
        };

        if (doctorChanged) {
            this.clearSlots();
            this.loadAvailableSlotsIfReady();
        }
    }

    handleFieldChange(event) {
        const fieldName = event.target.dataset.field;
        const nextValue = event.target.value;

        this.form = {
            ...this.form,
            [fieldName]: nextValue
        };

        if (fieldName === 'date') {
            this.clearSlots();
            this.errorMessage = '';
            this.loadAvailableSlotsIfReady();
        }
    }

    handleSlotChange(event) {
        this.form = {
            ...this.form,
            selectedSlotStartGmt: event.detail.value
        };
        this.errorMessage = '';
    }

    handleDoctorInput(event) {
        if (this.isDoctorSelectionLocked) {
            return;
        }

        const nextValue = event.target.value;
        this.form = {
            ...this.form,
            doctorQuery: nextValue
        };

        if (this.selectedDoctorId && nextValue !== this.selectedDoctorName) {
            this.selectedDoctorId = '';
            this.selectedDoctorName = '';
            this.clearSelectedAccount();
            this.clearSlots();
        }

        this.queueDoctorSearch(nextValue);
    }

    handleDoctorFocus() {
        if (this.isDoctorSelectionLocked) {
            return;
        }

        this.showDoctorMenu = true;
        this.queueDoctorSearch(this.form.doctorQuery);
    }

    handleDoctorBlur() {
        if (this.isDoctorSelectionLocked) {
            return;
        }

        window.clearTimeout(this.doctorSearchTimer);
        window.setTimeout(() => {
            this.showDoctorMenu = false;
        }, 150);
    }

    handleSelectDoctor(event) {
        if (this.isDoctorSelectionLocked) {
            return;
        }

        const selectedId = event.currentTarget.dataset.id;
        const selectedOption = this.doctorOptions.find((option) => option.id === selectedId);
        if (!selectedOption) {
            return;
        }

        this.selectedDoctorId = selectedOption.id;
        this.selectedDoctorName = selectedOption.displayLabel;
        this.form = {
            ...this.form,
            doctorQuery: selectedOption.displayLabel
        };
        this.showDoctorMenu = false;
        this.doctorOptions = [];
        this.errorMessage = '';
        this.clearSlots();

        if (selectedOption.accountId) {
            this.selectedAccountId = selectedOption.accountId;
            this.selectedAccountName = selectedOption.accountName;
            this.loadAvailableSlotsIfReady();
        } else {
            this.clearSelectedAccount();
        }
    }

    clearSelectedAccount() {
        this.selectedAccountId = '';
        this.selectedAccountName = '';
    }

    clearSlots() {
        this.availableSlots = [];
        this.slotSearchPerformed = false;
        this.form = {
            ...this.form,
            selectedSlotStartGmt: ''
        };
    }

    queueDoctorSearch(searchTerm) {
        if (this.isDoctorSelectionLocked) {
            return;
        }

        this.showDoctorMenu = true;
        window.clearTimeout(this.doctorSearchTimer);
        this.doctorSearchTimer = window.setTimeout(() => {
            this.loadDoctorOptions(searchTerm);
        }, SEARCH_DELAY_MS);
    }

    async loadDoctorOptions(searchTerm) {
        const sequence = ++this.doctorSearchSequence;
        this.isSearchingDoctors = true;
        this.doctorSearchPerformed = true;

        try {
            const results = await searchDoctorContacts({
                searchTerm,
                maxRows: 8
            });

            if (sequence !== this.doctorSearchSequence) {
                return;
            }

            this.doctorOptions = (results || []).map((option) => ({
                ...option,
                displayLabel: formatDoctorLabel(option.label)
            }));
        } catch (error) {
            if (sequence !== this.doctorSearchSequence) {
                return;
            }

            this.doctorOptions = [];
            this.errorMessage = error?.body?.message || 'Could not load doctor search results.';
        } finally {
            if (sequence === this.doctorSearchSequence) {
                this.isSearchingDoctors = false;
            }
        }
    }

    loadAvailableSlotsIfReady() {
        if (!this.form.date || !this.selectedDoctorId || !this.selectedAccountId) {
            return;
        }

        this.loadAvailableSlots();
    }

    async loadAvailableSlots() {
        const sequence = ++this.slotSearchSequence;
        this.isLoadingSlots = true;
        this.slotSearchPerformed = true;
        this.errorMessage = '';

        try {
            const results = await getAvailableSlots({
                patientLookupId: this.patientRecordId,
                doctorContactId: this.selectedDoctorId,
                providerAccountId: this.selectedAccountId,
                appointmentDateIso: this.form.date,
                excludeAppointmentId: null
            });

            if (sequence !== this.slotSearchSequence) {
                return;
            }

            this.availableSlots = results || [];

            const stillSelected = this.availableSlots.some(
                (slot) => slot.startTimeGmt === this.form.selectedSlotStartGmt
            );
            if (!stillSelected) {
                this.form = {
                    ...this.form,
                    selectedSlotStartGmt: ''
                };
            }
        } catch (error) {
            if (sequence !== this.slotSearchSequence) {
                return;
            }

            this.availableSlots = [];
            this.form = {
                ...this.form,
                selectedSlotStartGmt: ''
            };
            this.errorMessage = error?.body?.message || 'Could not load available slots.';
        } finally {
            if (sequence === this.slotSearchSequence) {
                this.isLoadingSlots = false;
            }
        }
    }

    validateForm() {
        if (!this.form.date) {
            return { valid: false, message: 'Choose a visit date.' };
        }

        if (!this.selectedDoctorId) {
            return { valid: false, message: 'Select a doctor before saving the appointment.' };
        }

        if (!this.selectedAccountId) {
            return { valid: false, message: 'Select a provider account before saving the appointment.' };
        }

        if (!this.form.selectedSlotStartGmt) {
            return { valid: false, message: 'Choose an available 30-minute time slot.' };
        }

        const selectedSlot = this.availableSlots.find(
            (slot) => slot.startTimeGmt === this.form.selectedSlotStartGmt
        );
        if (!selectedSlot) {
            return { valid: false, message: 'Choose a valid appointment slot.' };
        }

        return {
            valid: true,
            selectedSlot
        };
    }

    @api
    async submitForm() {
        if (this.isSaving) {
            return;
        }

        this.errorMessage = '';
        const validation = this.validateForm();
        if (!validation.valid) {
            this.errorMessage = validation.message;
            return;
        }

        this.isSaving = true;

        try {
            const appointmentId = await createPatientAppointment({
                patientLookupId: this.patientRecordId,
                doctorContactId: this.selectedDoctorId,
                providerAccountId: this.selectedAccountId,
                schedStartTimeGmt: validation.selectedSlot.startTimeGmt,
                durationMinutes: SLOT_DURATION_MINUTES,
                description: this.form.description
            });

            this.dispatchEvent(new ShowToastEvent({
                title: 'Appointment Created',
                message: 'The appointment has been booked successfully.',
                variant: 'success'
            }));

            this.dispatchEvent(new CustomEvent('success', {
                bubbles: true,
                composed: true,
                detail: { id: appointmentId }
            }));

            this.dispatchEvent(new CustomEvent('appointmentchange', {
                bubbles: true,
                composed: true,
                detail: { action: 'create', id: appointmentId }
            }));
        } catch (error) {
            this.errorMessage = error?.body?.message || 'Could not save the appointment.';
            this.dispatchEvent(new ShowToastEvent({
                title: 'Booking Failed',
                message: this.errorMessage,
                variant: 'error'
            }));
        } finally {
            this.isSaving = false;
        }
    }
}