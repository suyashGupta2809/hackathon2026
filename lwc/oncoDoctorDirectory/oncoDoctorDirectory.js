import { LightningElement, track, wire } from 'lwc';
import getDoctorDirectory from '@salesforce/apex/OncoDoctorDirectoryController.getDoctorDirectory';

const SPECIALTY_OPTIONS = [
    { label: 'All specialties', value: '' },
    { label: 'Breast Cancer', value: 'Breast Cancer' },
    { label: 'Lung Cancer', value: 'Lung Cancer' },
    { label: 'Colorectal Cancer', value: 'Colorectal Cancer' },
    { label: 'Blood Cancer / Leukemia', value: 'Blood Cancer' },
    { label: 'Brain Tumor', value: 'Brain Tumor' },
    { label: 'Prostate Cancer', value: 'Prostate Cancer' },
    { label: 'Cervical Cancer', value: 'Cervical Cancer' },
    { label: 'Skin Cancer', value: 'Skin Cancer' },
    { label: 'Liver Cancer', value: 'Liver Cancer' },
    { label: 'Pancreatic Cancer', value: 'Pancreatic Cancer' },
    { label: 'Screening / Prevention', value: 'Screening/Prevention' },
    { label: 'Seeking Second Opinion', value: 'Second Opinion' },
    { label: 'Other', value: 'Other' }
];

const RATING_OPTIONS = [
    { label: 'All ratings', value: '' },
    { label: '4.5 & up', value: '4.5' },
    { label: '4.0 & up', value: '4.0' },
    { label: '3.5 & up', value: '3.5' }
];

const formatDoctorLabel = (name) => {
    const trimmed = (name || '').trim();
    if (!trimmed) {
        return '';
    }

    return /^dr\.?\s/i.test(trimmed) ? trimmed : `Dr. ${trimmed}`;
};

const buildStars = (rating) => {
    const numericRating = Number(rating);
    if (!Number.isFinite(numericRating) || numericRating <= 0) {
        return 'Not rated';
    }

    const fullStars = Math.round(numericRating);
    return `${'★'.repeat(fullStars)}${'☆'.repeat(Math.max(0, 5 - fullStars))}`;
};

export default class OncoDoctorDirectory extends LightningElement {
    @track doctors = [];
    @track isLoading = true;
    @track errorMessage = '';
    @track filters = {
        specialty: '',
        rating: '',
        hospitalAccountId: ''
    };

    wiredDoctorsResult;

    @wire(getDoctorDirectory)
    wiredDoctorDirectory(result) {
        this.wiredDoctorsResult = result;
        const { data, error } = result;
        this.isLoading = false;

        if (data) {
            this.errorMessage = '';
            this.doctors = (data || []).map((doctor) => this.shapeDoctor(doctor));
            return;
        }

        if (error) {
            this.doctors = [];
            this.errorMessage = error?.body?.message || 'Could not load the doctor directory.';
        }
    }

    get specialtyOptions() {
        return SPECIALTY_OPTIONS;
    }

    get ratingOptions() {
        return RATING_OPTIONS;
    }

    get hospitalOptions() {
        const seen = new Set();
        const options = [{ label: 'All hospitals', value: '' }];

        this.doctors.forEach((doctor) => {
            if (!doctor.hospitalAccountId || seen.has(doctor.hospitalAccountId)) {
                return;
            }

            seen.add(doctor.hospitalAccountId);
            options.push({
                label: doctor.hospitalName,
                value: doctor.hospitalAccountId
            });
        });

        return options;
    }

    get hasDoctors() {
        return this.filteredDoctors.length > 0;
    }

    get hasAnyDoctors() {
        return this.doctors.length > 0;
    }

    get filteredDoctors() {
        const selectedSpecialty = this.filters.specialty;
        const minimumRating = Number(this.filters.rating);
        const selectedHospitalId = this.filters.hospitalAccountId;

        return this.doctors.filter((doctor) => {
            if (selectedSpecialty && !doctor.specialties.includes(selectedSpecialty)) {
                return false;
            }

            if (selectedHospitalId && doctor.hospitalAccountId !== selectedHospitalId) {
                return false;
            }

            if (Number.isFinite(minimumRating) && minimumRating > 0) {
                const doctorRating = Number(doctor.rating);
                if (!Number.isFinite(doctorRating) || doctorRating < minimumRating) {
                    return false;
                }
            }

            return true;
        });
    }

    get resultSummary() {
        const matchCount = this.filteredDoctors.length;
        if (!this.hasAnyDoctors) {
            return 'No doctors are available in the directory yet.';
        }

        if (matchCount === this.doctors.length) {
            return `${matchCount} doctor${matchCount === 1 ? '' : 's'} available`;
        }

        return `${matchCount} doctor${matchCount === 1 ? '' : 's'} match your filters`;
    }

    get hasActiveFilters() {
        return Boolean(this.filters.specialty || this.filters.rating || this.filters.hospitalAccountId);
    }

    shapeDoctor(doctor) {
        const numericRating = Number(doctor.rating);
        const ratingValue = Number.isFinite(numericRating) ? numericRating.toFixed(1) : '';
        const displayName = formatDoctorLabel(doctor.doctorName);
        const initials = displayName
            .replace(/^Dr\.\s*/i, '')
            .split(/\s+/)
            .filter(Boolean)
            .slice(0, 2)
            .map((part) => part[0])
            .join('')
            .toUpperCase();

        return {
            ...doctor,
            displayName,
            initials: initials || 'DR',
            ratingValue,
            ratingBadge: ratingValue ? `${ratingValue} / 5` : 'Not rated',
            ratingStars: buildStars(numericRating),
            specialties: doctor.specialties || [],
            specialtiesLabel: doctor.specialtiesLabel || 'General Oncology'
        };
    }

    handleFilterChange(event) {
        const fieldName = event.target.dataset.field;
        this.filters = {
            ...this.filters,
            [fieldName]: event.detail.value
        };
    }

    clearFilters() {
        this.filters = {
            specialty: '',
            rating: '',
            hospitalAccountId: ''
        };
    }

    handleAgentBook(event) {
        const doctor = this.doctors.find(
            (entry) => entry.contactId === event.currentTarget.dataset.id
        );
        if (!doctor) {
            return;
        }

        this.dispatchEvent(new CustomEvent('agentbook', {
            bubbles: true,
            composed: true,
            detail: doctor
        }));
    }

    handleManualBook(event) {
        const doctor = this.doctors.find(
            (entry) => entry.contactId === event.currentTarget.dataset.id
        );
        if (!doctor) {
            return;
        }

        this.dispatchEvent(new CustomEvent('manualbook', {
            bubbles: true,
            composed: true,
            detail: doctor
        }));
    }
}