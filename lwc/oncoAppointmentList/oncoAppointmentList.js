import { LightningElement, api, wire, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getPatientAppointments from '@salesforce/apex/OncoAppointmentController.getPatientAppointments';
import cancelAppointment from '@salesforce/apex/OncoAppointmentController.cancelAppointment';
import getAvailableSlots from '@salesforce/apex/OncoAppointmentController.getAvailableSlots';
import rescheduleAppointment from '@salesforce/apex/OncoAppointmentController.rescheduleAppointment';

const STATUS_CONFIG = {
    Confirmed: { label: 'Confirmed', cssClass: 'badge badge-green' },
    Pending: { label: 'Pending', cssClass: 'badge badge-amber' },
    Scheduled: { label: 'Scheduled', cssClass: 'badge badge-blue' },
    Cancelled: { label: 'Cancelled', cssClass: 'badge badge-red' },
    Completed: { label: 'Completed', cssClass: 'badge badge-gray' }
};
const HISTORY_STATUSES = new Set(['Cancelled', 'Completed']);

const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

const padNumber = (value) => String(value).padStart(2, '0');

const padDay = (d) => String(d).padStart(2, '0');
const formatClockTime = (d) => {
    if (!(d instanceof Date) || Number.isNaN(d.getTime())) return '';
    let h = d.getHours();
    const m = d.getMinutes();
    let ampm = 'AM';
    if (h >= 12) {
        ampm = 'PM';
        if (h > 12) h -= 12;
    }
    if (h === 0) h = 12;
    return `${h}:${String(m).padStart(2, '0')} ${ampm}`;
};

const fmtTime = (iso) => {
    if (!iso) return '';
    const d = new Date(iso);
    return formatClockTime(d);
};

const fmtDoctorName = (name) => {
    const trimmed = (name || '').trim();
    if (!trimmed) return '';
    return /^dr\.?\s/i.test(trimmed) ? trimmed : `Dr. ${trimmed}`;
};

const toDateInputValue = (iso) => {
    if (!iso) return '';
    const d = new Date(iso);
    return `${d.getFullYear()}-${padNumber(d.getMonth() + 1)}-${padNumber(d.getDate())}`;
};

export default class OncoAppointmentList extends NavigationMixin(LightningElement) {
    @api contactId;
    @api maxRows = 3;
    @api includeHistory = false;

    @track appointments = [];
    @track isLoading = true;
    @track hasError = false;
    @track errorMessage = '';
    @track isSubmitting = false;
    @track showRescheduleModal = false;
    @track rescheduleForm = {
        appointmentId: '',
        appointmentLabel: '',
        date: '',
        selectedSlotStartGmt: '',
        doctorContactId: '',
        providerAccountId: '',
        durationMinutes: 30
    };
    @track rescheduleAvailableSlots = [];
    @track isLoadingRescheduleSlots = false;

    wiredAppointmentsResult;
    rescheduleSlotSearchSequence = 0;

    @wire(getPatientAppointments, {
        contactId: '$contactId',
        maxRows: '$maxRows',
        includeHistory: '$includeHistory'
    })
    wiredAppointments(result) {
        this.wiredAppointmentsResult = result;
        const { error, data } = result;
        this.isLoading = false;

        if (data) {
            this.hasError = false;
            this.appointments = data.map((appt) => this._shape(appt));
            this.notifyAppointmentSummary();
        } else if (error) {
            this.hasError = true;
            this.errorMessage = error?.body?.message || 'Could not load appointments.';
            this.appointments = [];
            this.notifyAppointmentSummary();
            console.error('[oncoAppointmentList] wire error', error);
        }
    }

    get hasAppointments() {
        return this.appointments.length > 0;
    }

    get isEmpty() {
        return !this.isLoading && !this.hasError && !this.hasAppointments;
    }

    get cardClass() {
        return this.includeHistory ? 'card card-history' : 'card';
    }

    get cardTitle() {
        return this.includeHistory ? 'All Appointments' : 'Upcoming Appointments';
    }

    get emptyStateText() {
        return this.includeHistory
            ? 'No appointments found for this patient yet.'
            : 'No upcoming appointments';
    }

    get showViewAllAction() {
        return !this.includeHistory;
    }

    get upcomingAppointments() {
        const rows = this.appointments.filter((appt) => !appt.isPast);
        return [...rows].sort((left, right) => left.sortTimeValue - right.sortTimeValue);
    }

    get previousAppointments() {
        const rows = this.appointments.filter((appt) => appt.isPast);
        return [...rows].sort((left, right) => right.sortTimeValue - left.sortTimeValue);
    }

    get hasUpcomingAppointments() {
        return this.upcomingAppointments.length > 0;
    }

    get hasPreviousAppointments() {
        return this.previousAppointments.length > 0;
    }

    get showHistorySections() {
        return this.includeHistory;
    }

    get showSingleList() {
        return !this.includeHistory;
    }

    get upcomingSectionCountLabel() {
        return `${this.upcomingAppointments.length} item${this.upcomingAppointments.length === 1 ? '' : 's'}`;
    }

    get previousSectionCountLabel() {
        return `${this.previousAppointments.length} item${this.previousAppointments.length === 1 ? '' : 's'}`;
    }

    get rescheduleSaveDisabled() {
        const { date, selectedSlotStartGmt } = this.rescheduleForm;
        return this.isSubmitting || this.isLoadingRescheduleSlots || !date || !selectedSlotStartGmt;
    }

    get hasRescheduleSlots() {
        return this.rescheduleAvailableSlots.length > 0;
    }

    get rescheduleSlotSelectionDisabled() {
        return this.isSubmitting || this.isLoadingRescheduleSlots;
    }

    get selectedRescheduleSlot() {
        return this.rescheduleAvailableSlots.find(
            (slot) => slot.startTimeGmt === this.rescheduleForm.selectedSlotStartGmt
        ) || null;
    }

    get rescheduleDisplaySlots() {
        return this.rescheduleAvailableSlots.map((slot) => ({
            ...slot,
            isSelected: slot.startTimeGmt === this.rescheduleForm.selectedSlotStartGmt,
            className: [
                'slot-choice',
                slot.startTimeGmt === this.rescheduleForm.selectedSlotStartGmt
                    ? 'slot-choice-selected'
                    : ''
            ].filter(Boolean).join(' ')
        }));
    }

    get rescheduleDurationLabel() {
        const minutes = Number(this.rescheduleForm.durationMinutes);
        if (!Number.isFinite(minutes) || minutes <= 0) {
            return '';
        }

        if (minutes % 60 === 0) {
            const hours = minutes / 60;
            return `${hours} hour${hours === 1 ? '' : 's'}`;
        }

        return `${minutes} minutes`;
    }

    _shape(raw) {
        const startValue = raw.SchedStartTime || raw.ArrivalWindowStartTime;
        const start = startValue ? new Date(startValue) : new Date();
        const fallbackEnd = new Date(start.getTime() + (30 * 60 * 1000));
        const endIso = raw.SchedEndTime || fallbackEnd.toISOString();
        const end = new Date(endIso);
        const durationMs = end.getTime() - start.getTime();
        const durationMinutes = durationMs > 0 ? Math.round(durationMs / 60000) : 30;
        const status = raw.Status || 'Scheduled';
        const cfg = STATUS_CONFIG[status] || STATUS_CONFIG.Scheduled;
        const isVirtual = (raw.Subject || '').toLowerCase().includes('virtual');
        const sortTimeValue = start.getTime();
        const isPast = HISTORY_STATUSES.has(status) || sortTimeValue < Date.now();
        const isActionableStatus = ['Confirmed', 'Pending', 'Scheduled'].includes(status);
        const detailLine = [
            raw.ProviderAccountName,
            isVirtual ? 'Virtual' : raw.ServiceTerritoryName
        ].filter(Boolean).join(' - ');

        return {
            id: raw.Id,
            appointmentNumber: raw.AppointmentNumber || '',
            day: padDay(start.getDate()),
            month: MONTH_SHORT[start.getMonth()],
            dateAriaLabel: start.toLocaleDateString('en-IN', { dateStyle: 'long' }),
            doctorName: raw.ContactName
                ? fmtDoctorName(raw.ContactName)
                : raw.ServiceResource?.Name
                || raw.AppointmentWith__c
                || '-',
            detailLine,
            time: fmtTime(raw.SchedStartTime || raw.ArrivalWindowStartTime),
            statusLabel: cfg.label,
            badgeClass: cfg.cssClass,
            isVirtual,
            isPast,
            canJoin: false,
            canReschedule: !isPast && isActionableStatus,
            canCancel: !isPast && isActionableStatus,
            doctorContactId: raw.ContactId,
            providerAccountId: raw.ProviderAccountId,
            startTimeGmt: raw.SchedStartTime,
            startIso: raw.SchedStartTime,
            endIso,
            durationMinutes,
            sortTimeValue
        };
    }

    async refreshAppointments(action) {
        this.isLoading = true;
        await refreshApex(this.wiredAppointmentsResult);
        this.dispatchEvent(new CustomEvent('appointmentchange', {
            bubbles: true,
            composed: true,
            detail: { action }
        }));
    }

    notifyAppointmentSummary() {
        this.dispatchEvent(new CustomEvent('appointmentsummary', {
            bubbles: true,
            composed: true,
            detail: {
                upcomingCount: this.upcomingAppointments.length
            }
        }));
    }

    handleJoin(evt) {
        const id = evt.currentTarget.dataset.id;
        const appt = this.appointments.find((a) => a.id === id);
        this[NavigationMixin.Navigate]({
            type: 'standard__webPage',
            attributes: { url: appt?.videoUrl || '#' }
        });
    }

    handleReschedule(evt) {
        const id = evt.currentTarget.dataset.id;
        const appt = this.appointments.find((item) => item.id === id);
        if (!appt || this.isSubmitting) {
            return;
        }

        this.showRescheduleModal = true;
        this.rescheduleForm = {
            appointmentId: appt.id,
            appointmentLabel: appt.appointmentNumber || appt.doctorName,
            date: toDateInputValue(appt.startIso),
            selectedSlotStartGmt: appt.startTimeGmt || '',
            doctorContactId: appt.doctorContactId || '',
            providerAccountId: appt.providerAccountId || '',
            durationMinutes: appt.durationMinutes || 30
        };
        this.loadRescheduleSlots();
    }

    handleCloseRescheduleModal() {
        if (this.isSubmitting) {
            return;
        }

        this.resetRescheduleModal();
    }

    resetRescheduleModal() {
        this.showRescheduleModal = false;
        this.rescheduleAvailableSlots = [];
        this.rescheduleForm = {
            appointmentId: '',
            appointmentLabel: '',
            date: '',
            selectedSlotStartGmt: '',
            doctorContactId: '',
            providerAccountId: '',
            durationMinutes: 30
        };
    }

    handleRescheduleBackdrop(event) {
        if (event.target === event.currentTarget) {
            this.handleCloseRescheduleModal();
        }
    }

    handleRescheduleFieldChange(event) {
        const fieldName = event.target.dataset.field;
        this.rescheduleForm = {
            ...this.rescheduleForm,
            [fieldName]: event.target.value
        };

        if (fieldName === 'date') {
            this.rescheduleForm = {
                ...this.rescheduleForm,
                selectedSlotStartGmt: ''
            };
            this.loadRescheduleSlots();
        }
    }

    handleRescheduleSlotSelect(event) {
        if (this.rescheduleSlotSelectionDisabled) {
            return;
        }

        this.rescheduleForm = {
            ...this.rescheduleForm,
            selectedSlotStartGmt: event.currentTarget.dataset.value
        };
    }

    async loadRescheduleSlots() {
        const {
            appointmentId,
            date,
            doctorContactId,
            providerAccountId
        } = this.rescheduleForm;

        if (!appointmentId || !date || !doctorContactId || !providerAccountId) {
            this.rescheduleAvailableSlots = [];
            return;
        }

        const sequence = ++this.rescheduleSlotSearchSequence;
        this.isLoadingRescheduleSlots = true;

        try {
            const results = await getAvailableSlots({
                patientLookupId: this.contactId,
                doctorContactId,
                providerAccountId,
                appointmentDateIso: date,
                excludeAppointmentId: appointmentId
            });

            if (sequence !== this.rescheduleSlotSearchSequence) {
                return;
            }

            this.rescheduleAvailableSlots = results || [];
            const stillSelected = this.rescheduleAvailableSlots.some(
                (slot) => slot.startTimeGmt === this.rescheduleForm.selectedSlotStartGmt
            );
            if (!stillSelected) {
                this.rescheduleForm = {
                    ...this.rescheduleForm,
                    selectedSlotStartGmt: ''
                };
            }
        } catch (err) {
            if (sequence !== this.rescheduleSlotSearchSequence) {
                return;
            }

            this.rescheduleAvailableSlots = [];
            this.dispatchEvent(new ShowToastEvent({
                title: 'Availability Unavailable',
                message: err?.body?.message || 'Could not load available slots.',
                variant: 'error'
            }));
        } finally {
            if (sequence === this.rescheduleSlotSearchSequence) {
                this.isLoadingRescheduleSlots = false;
            }
        }
    }

    async handleSaveReschedule() {
        const { appointmentId, selectedSlotStartGmt, durationMinutes } = this.rescheduleForm;
        const selectedSlot = this.selectedRescheduleSlot;

        if (!selectedSlotStartGmt || !selectedSlot) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Invalid Time',
                message: 'Choose an available start time.',
                variant: 'error'
            }));
            return;
        }

        if (!Number.isFinite(Number(durationMinutes)) || Number(durationMinutes) <= 0) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Invalid Duration',
                message: 'This appointment does not have a valid duration to reschedule.',
                variant: 'error'
            }));
            return;
        }

        this.isSubmitting = true;
        try {
            await rescheduleAppointment({
                appointmentId,
                schedStartTimeGmt: selectedSlot.startTimeGmt,
                schedEndTimeGmt: selectedSlot.endTimeGmt
            });

            this.resetRescheduleModal();
            this.dispatchEvent(new ShowToastEvent({
                title: 'Appointment Rescheduled',
                message: 'Your appointment has been updated successfully.',
                variant: 'success'
            }));
            await this.refreshAppointments('reschedule');
        } catch (err) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Reschedule Failed',
                message: err?.body?.message || 'Please try again.',
                variant: 'error'
            }));
        } finally {
            this.isSubmitting = false;
        }
    }

    async handleCancel(evt) {
        const id = evt.currentTarget.dataset.id;
        this.isSubmitting = true;
        try {
            await cancelAppointment({ appointmentId: id });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Appointment Cancelled',
                message: 'Your appointment has been cancelled successfully.',
                variant: 'success'
            }));
            await this.refreshAppointments('cancel');
        } catch (err) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Cancel Failed',
                message: err?.body?.message || 'Please try again.',
                variant: 'error'
            }));
        } finally {
            this.isSubmitting = false;
        }
    }

    handleViewAll() {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: {
                objectApiName: 'ServiceAppointment',
                actionName: 'list'
            }
        });
    }

    handleBookNew() {
        this.dispatchEvent(new CustomEvent('booknew', {
            bubbles: true,
            composed: true
        }));
    }
}
