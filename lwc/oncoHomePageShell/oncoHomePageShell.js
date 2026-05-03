import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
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

export default class OncoHomePageShell extends NavigationMixin(LightningElement) {
    @api patientRecordId = '';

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

    connectedCallback() {
        if (this.patientRecordId && !this.patientAccountId) {
            this.patientAccountId = this.patientRecordId;
        }
    }

    @wire(getPatientIdentity)
    wiredIdentity({ data, error }) {
        if (data) {
            this.patientAccountId = data.accountId || this.patientAccountId || '';
            this.patientContactId = data.contactId || '';
        }

        if (error) {
            console.error('OncoHomePageShell - getPatientIdentity error:', error);
        }
    }

    @wire(getPatientContext, { accountId: '$patientAccountId' })
    wiredPatient({ data, error }) {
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
            console.error('OncoHomePageShell - getPatientContext error:', error);
        }
    }

    get displayPatientId() {
        return this.patientAccountId || '--';
    }

    get greeting() {
        const hour = new Date().getHours();
        if (hour < 12) return 'Good morning';
        if (hour < 17) return 'Good afternoon';
        return 'Good evening';
    }

    get todayDate() {
        return new Date().toLocaleDateString('en-GB', {
            weekday: 'long',
            day: 'numeric',
            month: 'long',
            year: 'numeric'
        });
    }

    handleStatClick(event) {
        const page = event.detail.page;
        if (page) {
            this.activePage = page;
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

    handleLocateCare() {
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: { name: 'locate-care' }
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