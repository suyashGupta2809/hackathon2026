import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import getPatientContext from '@salesforce/apex/OncoHomeController.getPatientContext';
import getPatientIdentity from '@salesforce/apex/OncoHomeController.getPatientIdentity';

const NAV_PAGES = [
    'dashboard',
    'appointments',
    'doctors',
    'messages',
    'careplan',
    'records',
    'medication'
];

const NAV_URLS = {
    dashboard: '/s/',
    appointments: '/s/my-appointments',
    doctors: '/s/find-a-doctor',
    messages: '/s/messages',
    careplan: '/s/care-plan',
    records: '/s/health-records',
    medication: '/s/medication'
};

const normalizePath = (value) => {
    const raw = (value || '').toLowerCase().trim();
    if (!raw) {
        return '';
    }

    return raw.length > 1 ? raw.replace(/\/+$/, '') : raw;
};

const resolvePageFromPath = (pathname) => {
    const normalizedPath = normalizePath(pathname);
    if (!normalizedPath) {
        return 'dashboard';
    }

    const routeMatchers = [
        ['appointments', NAV_URLS.appointments],
        ['doctors', NAV_URLS.doctors],
        ['messages', NAV_URLS.messages],
        ['careplan', NAV_URLS.careplan],
        ['records', NAV_URLS.records],
        ['medication', NAV_URLS.medication]
    ];

    const matchingPage = routeMatchers.find(([, pathSuffix]) => (
        normalizedPath.endsWith(normalizePath(pathSuffix))
    ));

    return matchingPage ? matchingPage[0] : 'dashboard';
};

export default class OncoHomeShell extends NavigationMixin(LightningElement) {
    @api patientRecordId = '';
    @api agentforceEnabled;
    @api agentforceSiteUrl = '';
    @api agentforceScrt2Url = '';
    @api agentforceDeploymentName = '';
    @api agentforceOrgId = '';
    @api agentforceAccountFieldName = '';
    @api agentforceAgentApiName = '';
    @api agentforceAgentActionVersion = '';

    @track activePage = 'dashboard';
    @track patientName = '';
    @track patientFirstName = '';
    @track patientInitials = '';
    @track patientAccountId = '';
    @track patientContactId = '';
    @track upcomingCount = 0;
    @track unreadCount = 0;
    @track hasNotifications = false;
    @track nextApptLabel = '';
    @track showAppointmentsModal = false;
    @track showDoctorBookingModal = false;
    @track selectedDoctorForBooking = null;
    wiredPatientResult;

    connectedCallback() {
        this.syncActivePageFromLocation();

        if (this.patientRecordId && !this.patientAccountId) {
            this.patientAccountId = this.patientRecordId;
        }
    }

    @wire(CurrentPageReference)
    wiredPageReference() {
        this.syncActivePageFromLocation();
    }

    @wire(getPatientIdentity)
    wiredIdentity({ data, error }) {
        if (data) {
            this.patientAccountId = data.accountId || this.patientAccountId || '';
            this.patientContactId = data.contactId || '';
        }

        if (error) {
            console.error('OncoHomeShell - getPatientIdentity error:', error);
        }
    }

    @wire(getPatientContext, { accountId: '$patientAccountId' })
    wiredPatient(result) {
        this.wiredPatientResult = result;
        const { data, error } = result;

        if (data) {
            this.patientName = data.fullName;
            this.patientFirstName = data.firstName;
            this.patientInitials = data.initials;
            this.upcomingCount = data.upcomingAppointments;
            this.unreadCount = data.unreadMessages;
            this.hasNotifications = data.hasNotifications;
            this.nextApptLabel = data.nextAppointmentLabel;
        }

        if (error) {
            console.error('OncoHomeShell - getPatientContext error:', error);
        }
    }

    get displayPatientId() {
        return this.patientAccountId || '--';
    }

    get appointmentLookupId() {
        return this.patientContactId || this.patientAccountId || this.patientRecordId || '';
    }

    get greeting() {
        const hour = new Date().getHours();
        if (hour < 12) return 'Good morning';
        if (hour < 17) return 'Good afternoon';
        return 'Good evening';
    }

    get isAppointmentsPage() {
        return this.activePage === 'appointments';
    }

    get isDoctorsPage() {
        return this.activePage === 'doctors';
    }

    get isDashboardPage() {
        return !this.isAppointmentsPage && !this.isDoctorsPage;
    }

    get hasSelectedDoctorForBooking() {
        return !!this.selectedDoctorForBooking;
    }

    get selectedDoctorBookingId() {
        return this.selectedDoctorForBooking?.contactId || '';
    }

    get selectedDoctorBookingName() {
        return this.selectedDoctorForBooking?.displayName
            || this.selectedDoctorForBooking?.doctorName
            || 'Selected doctor';
    }

    get selectedDoctorBookingHospitalId() {
        return this.selectedDoctorForBooking?.hospitalAccountId || '';
    }

    get selectedDoctorBookingHospitalName() {
        return this.selectedDoctorForBooking?.hospitalName || 'Hospital unavailable';
    }

    get todayDate() {
        return new Date().toLocaleDateString('en-GB', {
            weekday: 'long',
            day: 'numeric',
            month: 'long',
            year: 'numeric'
        });
    }

    get appointmentsHeadline() {
        return 'Every visit, all in one place';
    }

    get appointmentsSummary() {
        return 'Review upcoming appointments and previous visits for this patient without leaving the portal.';
    }

    get appointmentsStatLabel() {
        return `${this.upcomingCount} upcoming`;
    }

    syncActivePageFromLocation() {
        this.activePage = resolvePageFromPath(window.location?.pathname);
    }

    handleStatClick(event) {
        const page = event.detail.page;
        if (page === 'appointments') {
            this.showAppointmentsModal = true;
            return;
        }

        if (page) {
            this.activePage = page;
        }
    }

    handleCloseAppointmentsModal() {
        this.showAppointmentsModal = false;
    }

    handleAppointmentsModalBackdrop(event) {
        if (event.target === event.currentTarget) {
            this.handleCloseAppointmentsModal();
        }
    }

    handleAppointmentsModalKeydown(event) {
        if (event.key === 'Escape') {
            this.handleCloseAppointmentsModal();
        }
    }

    get upcomingAriaLabel() {
        return `${this.upcomingCount} upcoming`;
    }

    get unreadAriaLabel() {
        return `${this.unreadCount} unread`;
    }

    _navClass(page) {
        return `sb-item ${this.activePage === page ? 'active' : ''}`;
    }

    get navClassDashboard() { return this._navClass('dashboard'); }
    get navClassAppointments() { return this._navClass('appointments'); }
    get navClassDoctors() { return this._navClass('doctors'); }
    get navClassMessages() { return this._navClass('messages'); }
    get navClassCarePlan() { return this._navClass('careplan'); }
    get navClassRecords() { return this._navClass('records'); }
    get navClassMedication() { return this._navClass('medication'); }

    get isCurrentDashboard() { return this.activePage === 'dashboard' ? 'page' : 'false'; }
    get isCurrentAppointments() { return this.activePage === 'appointments' ? 'page' : 'false'; }
    get isCurrentDoctors() { return this.activePage === 'doctors' ? 'page' : 'false'; }
    get isCurrentMessages() { return this.activePage === 'messages' ? 'page' : 'false'; }
    get isCurrentCarePlan() { return this.activePage === 'careplan' ? 'page' : 'false'; }
    get isCurrentRecords() { return this.activePage === 'records' ? 'page' : 'false'; }
    get isCurrentMedication() { return this.activePage === 'medication' ? 'page' : 'false'; }

    handleNav(event) {
        const page = event.currentTarget.dataset.page;
        if (!NAV_PAGES.includes(page) || page === this.activePage) return;

        this.activePage = page;

        this.dispatchEvent(
            new CustomEvent('navigate', {
                bubbles: true,
                composed: true,
                detail: { page }
            })
        );

        if (NAV_URLS[page]) {
            this[NavigationMixin.Navigate]({
                type: 'standard__webPage',
                attributes: {
                    url: NAV_URLS[page]
                }
            });
        }
    }

    handleBookAppointment() {
        this.dispatchEvent(
            new CustomEvent('bookappointment', { bubbles: true, composed: true })
        );
    }

    handleDoctorAgentBook(event) {
        const doctor = event.detail;
        if (!doctor) {
            return;
        }

        const agentWidget = this.template.querySelector('c-oncoagentforcewidget');
        if (!agentWidget?.submitSuggestedPrompt) {
            return;
        }

        const specialtyContext = doctor.specialtiesLabel
            ? ` Specialty focus: ${doctor.specialtiesLabel}.`
            : '';
        const patientContext = this.patientAccountId
            ? ` The patient account is ${this.patientAccountId}.`
            : '';
        const prompt =
            `Please help me book an appointment with ${doctor.displayName || doctor.doctorName} at `
            + `${doctor.hospitalName}.${specialtyContext}${patientContext}`;

        if (agentWidget.scrollIntoView) {
            agentWidget.scrollIntoView({
                behavior: 'smooth',
                block: 'start'
            });
        }

        agentWidget.submitSuggestedPrompt(prompt);
    }

    handleDoctorManualBook(event) {
        const doctor = event.detail;
        if (!doctor) {
            return;
        }

        this.selectedDoctorForBooking = doctor;
        this.showDoctorBookingModal = true;
    }

    handleCloseDoctorBookingModal() {
        this.showDoctorBookingModal = false;
        this.selectedDoctorForBooking = null;
    }

    handleDoctorBookingModalBackdrop(event) {
        if (event.target === event.currentTarget) {
            this.handleCloseDoctorBookingModal();
        }
    }

    handleDoctorBookingModalKeydown(event) {
        if (event.key === 'Escape') {
            this.handleCloseDoctorBookingModal();
        }
    }

    async handleSubmitDoctorBooking() {
        const bookingForm = this.template.querySelector('c-create-service-appointment');
        if (!bookingForm?.submitForm) {
            return;
        }

        await bookingForm.submitForm();
    }

    async handleDoctorBookingSuccess() {
        this.handleCloseDoctorBookingModal();
        await this.handleAppointmentChange();
    }

    async handleAppointmentChange() {
        const refreshTasks = [];

        if (this.wiredPatientResult) {
            refreshTasks.push(refreshApex(this.wiredPatientResult));
        }

        const statsDashboard = this.template.querySelector('c-onco-stats-dashboard');
        if (statsDashboard?.refreshStats) {
            refreshTasks.push(statsDashboard.refreshStats());
        }

        await Promise.allSettled(refreshTasks);
    }

    async handleAgentAppointmentChange() {
        await this.handleAppointmentChange();
    }

    handleAppointmentSummary(event) {
        const nextCount = event?.detail?.upcomingCount;
        if (Number.isFinite(nextCount)) {
            this.upcomingCount = nextCount;
        }
    }

    handleLocateCare() {
        this.activePage = 'doctors';
        this[NavigationMixin.Navigate]({
            type: 'standard__webPage',
            attributes: {
                url: NAV_URLS.doctors
            }
        });
    }

    handleNotifications() {
        this.dispatchEvent(
            new CustomEvent('opennotifications', { bubbles: true, composed: true })
        );
    }

    handleLogout() {
        this[NavigationMixin.Navigate]({
            type: 'comm__loginPage',
            attributes: { actionName: 'logout' }
        });
    }
}
