import { LightningElement, track } from 'lwc';
import searchDoctors from '@salesforce/apex/DoctorSearchController.searchDoctors';

export default class FindADoctor extends LightningElement {
    @track searchTerm = '';
    @track doctors = [];
    @track isLoading = false;

    _searchTimeout;

    // ── Computed States ──────────────────────────────────────────
    get showEmptyState() {
        return !this.searchTerm && !this.isLoading && this.doctors.length === 0;
    }

    get showNoResults() {
        return !!this.searchTerm && !this.isLoading && this.doctors.length === 0;
    }

    get showResults() {
        return !this.isLoading && this.doctors.length > 0;
    }

    get pluralSuffix() {
        return this.doctors.length === 1 ? '' : 's';
    }

    // ── Search Handler ───────────────────────────────────────────
    handleSearch(event) {
        this.searchTerm = event.target.value;
        clearTimeout(this._searchTimeout);

        if (!this.searchTerm || !this.searchTerm.trim()) {
            this.doctors = [];
            this.isLoading = false;
            return;
        }

        this.isLoading = true;

        this._searchTimeout = setTimeout(() => {
            this.fetchDoctors(this.searchTerm.trim());
        }, 300);
    }

    clearSearch() {
        this.searchTerm = '';
        this.doctors = [];
        this.isLoading = false;
        clearTimeout(this._searchTimeout);
    }

    // ── Apex Call ────────────────────────────────────────────────
    async fetchDoctors(term) {
        try {
            const raw = await searchDoctors({ searchTerm: term });

            // DO NOT use spread (...rec) — LWC freezes Apex response objects,
            // and spreading loses nested related-object references.
            // Explicitly map every field needed by the template instead.
            this.doctors = raw.map(rec => {
                const doctorName   = rec.PractitionerFacility ? rec.PractitionerFacility.Name    : '';
                const hospitalName = rec.Account              ? rec.Account.Name                  : '';
                const rating       = rec.PractitionerFacility ? rec.PractitionerFacility.Rating__c : null;

                return {
                    Id            : rec.Id,
                    deptName      : rec.Name,          // CareProviderFacilitySpecialty.Name = department
                    doctorName    : doctorName,         // PractitionerFacility.Name
                    hospitalName  : hospitalName,       // Account.Name
                    initials      : this.getInitials(doctorName),
                    ratingDisplay : rating != null ? parseFloat(rating).toFixed(1) : 'N/A'
                };
            });

        } catch (err) {
            console.error('DoctorSearch error:', JSON.stringify(err));
            this.doctors = [];
        } finally {
            this.isLoading = false;
        }
    }

    // ── Helpers ──────────────────────────────────────────────────
    getInitials(name) {
        if (!name) return '?';
        const parts = name.trim().split(/\s+/);
        return parts.length === 1
            ? parts[0].charAt(0).toUpperCase()
            : (parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
    }
}