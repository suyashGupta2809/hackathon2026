import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin }                    from 'lightning/navigation';
import { refreshApex }                        from '@salesforce/apex';
import getPatientStats                        from '@salesforce/apex/OncoHomeController.getPatientStats';

export default class OncoStatsDashboard extends NavigationMixin(LightningElement) {

    // ── Public Props ──────────────────────────────────────────────────
    @api patientRecordId = '';   // Patient Account Id or Contact Id

    // ── Tracked State ─────────────────────────────────────────────────
    @track isLoading  = true;
    @track hasError   = false;
    @track errorMessage = '';

    // ── Raw Stats from Apex ───────────────────────────────────────────
    @track upcomingAppointments  = 0;
    @track careTeamMembers       = 0;
    @track activeCarePlans       = 0;
    @track unreadMessages        = 0;
    @track urgentMessages        = 0;
    @track nextAppointmentLabel  = '';
    @track leadDoctorName        = '';
    @track carePlanProgressLabel = '';
    @track hasCarePlanReviewDue  = false;
    @track appointmentTrendUp    = false;
    wiredStatsResult;

    // ── Wire: fetch all stats in one Apex call ────────────────────────
    @wire(getPatientStats, { accountId: '$patientRecordId' })
    wiredStats(result) {
        this.wiredStatsResult = result;
        this.isLoading = false;
        const { data, error } = result;

        if (data) {
            this.hasError               = false;
            this.upcomingAppointments   = data.upcomingAppointments  ?? 0;
            this.careTeamMembers        = data.careTeamMembers       ?? 0;
            this.activeCarePlans        = data.activeCarePlans       ?? 0;
            this.unreadMessages         = data.unreadMessages        ?? 0;
            this.urgentMessages         = data.urgentMessages        ?? 0;
            this.nextAppointmentLabel   = data.nextAppointmentLabel  ?? 'No upcoming';
            this.leadDoctorName         = data.leadDoctorName        ?? '';
            this.carePlanProgressLabel  = data.carePlanProgressLabel ?? '';
            this.hasCarePlanReviewDue   = data.hasCarePlanReviewDue  ?? false;
            this.appointmentTrendUp     = data.appointmentTrendUp    ?? false;
        }

        if (error) {
            this.hasError     = true;
            this.errorMessage = error?.body?.message ?? 'Could not load dashboard stats.';
            console.error('oncoStatsDashboard error:', error);
        }
    }

    // ── Computed ──────────────────────────────────────────────────────
    get hasUrgentMessages() {
        return this.urgentMessages > 0;
    }

    // ── Retry ─────────────────────────────────────────────────────────
    handleRetry() {
        this.isLoading  = true;
        this.hasError   = false;
        refreshApex(this.wiredStatsResult);
    }

    @api
    refreshStats() {
        if (!this.wiredStatsResult) {
            return Promise.resolve();
        }

        this.isLoading = true;
        this.hasError = false;
        return refreshApex(this.wiredStatsResult);
    }

    // ── Navigation Handlers ───────────────────────────────────────────
    handleAppointmentsClick() {
        this._navigate('appointments');
    }

    handleCareTeamClick() {
        this._navigate('careplan');
    }

    handleCarePlanClick() {
        this._navigate('careplan');
    }

    handleMessagesClick() {
        this._navigate('messages');
    }

    _navigate(page) {
        this.dispatchEvent(new CustomEvent('statclick', {
            bubbles  : true,
            composed : true,
            detail   : { page }
        }));
    }
}