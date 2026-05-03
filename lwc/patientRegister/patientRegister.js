import { LightningElement, api, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import registerPatient from '@salesforce/apex/PatientRegistrationController.registerPatient';
import checkEmailExists from '@salesforce/apex/PatientRegistrationController.checkEmailExists';

export default class PatientRegister extends NavigationMixin(LightningElement) {
    @api title = 'Patient Registration';
    @track currentStep = 1;
    @track isLoading = false;
    @track errorMessage = '';
    @track successMessage = '';
    @track isSuccess = false;
    @track patientId = '';
    @track selectedBloodGroup = '';
    @track selectedStage = '';
    @track showPassword = false;

    @track formData = {
        firstName: '',
        lastName: '',
        dateOfBirth: '',
        gender: '',
        bloodGroup: '',
        nationalId: '',
        email: '',
        countryCode: '+91',
        phone: '',
        addressLine1: '',
        city: '',
        state: '',
        pinCode: '',
        emergencyContact: '',
        cancerType: '',
        treatmentStage: '',
        referredBy: '',
        insuranceProvider: '',
        policyNumber: '',
        referralSource: '',
        password: '',
        confirmPassword: '',
        preferredLanguage: 'English',
        consentTerms: false,
        consentHipaa: false,
        consentMarketing: false
    };

    bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

    treatmentStages = [
        { value: 'Newly Diagnosed', label: 'Newly Diagnosed', icon: 'Dx' },
        { value: 'In Treatment', label: 'In Treatment', icon: 'Rx' },
        { value: 'Remission', label: 'Remission', icon: 'OK' },
        { value: 'Survivorship', label: 'Survivorship', icon: 'SV' },
        { value: 'Palliative Care', label: 'Palliative Care', icon: 'PC' },
        { value: 'Screening', label: 'Screening', icon: 'SC' }
    ];

    get steps() {
        const labels = ['Personal Info', 'Contact', 'Medical Info', 'Account Setup'];
        return labels.map((label, index) => ({
            id: index + 1,
            num: index + 1,
            label,
            completed: this.currentStep > index + 1,
            cls: `step-item ${this.currentStep === index + 1 ? 'step-active' : ''} ${this.currentStep > index + 1 ? 'step-done' : ''}`
        }));
    }

    get stepSubtitle() {
        const subtitles = [
            'Tell us about yourself',
            'How can we reach you?',
            'Help us understand your care needs',
            'Set up your secure login credentials'
        ];
        return subtitles[this.currentStep - 1];
    }

    get progressStyle() {
        return `width: ${(this.currentStep / 4) * 100}%`;
    }

    get isStep1() { return this.currentStep === 1; }
    get isStep2() { return this.currentStep === 2; }
    get isStep3() { return this.currentStep === 3; }
    get isStep4() { return this.currentStep === 4; }
    get showBack() { return this.currentStep > 1; }
    get passwordType() { return this.showPassword ? 'text' : 'password'; }

    get passwordStrength() {
        const passwordValue = this.formData.password;
        if (!passwordValue) return 0;
        let score = 0;
        if (passwordValue.length >= 8) score++;
        if (/[A-Z]/.test(passwordValue)) score++;
        if (/[0-9]/.test(passwordValue)) score++;
        if (/[^A-Za-z0-9]/.test(passwordValue)) score++;
        return score;
    }

    get passwordStrengthLabel() {
        const labels = ['', 'Weak', 'Fair', 'Good', 'Strong'];
        return labels[this.passwordStrength] || '';
    }

    get pwFillStyle() {
        const colors = ['', '#EF4444', '#F59E0B', '#3B82F6', '#10B981'];
        const percent = (this.passwordStrength / 4) * 100;
        return `width: ${percent}%; background: ${colors[this.passwordStrength] || '#E2E8F0'}`;
    }

    get treatmentStagesComputed() {
        return this.treatmentStages.map((stage) => ({
            ...stage,
            cls: `stage-btn ${this.selectedStage === stage.value ? 'stage-active' : ''}`
        }));
    }

    get bloodGroupsComputed() {
        return this.bloodGroups.map((group) => ({
            value: group,
            cls: `bg-btn ${this.selectedBloodGroup === group ? 'bg-active' : ''}`
        }));
    }

    handleInputChange(event) {
        const field = event.target.dataset.field;
        this.formData = { ...this.formData, [field]: event.target.value };
        this.errorMessage = '';
    }

    handleCheckbox(event) {
        const field = event.target.dataset.field;
        this.formData = { ...this.formData, [field]: event.target.checked };
    }

    selectBloodGroup(event) {
        const value = event.currentTarget.dataset.value;
        this.selectedBloodGroup = value;
        this.formData = { ...this.formData, bloodGroup: value };
    }

    selectStage(event) {
        const value = event.currentTarget.dataset.value;
        this.selectedStage = value;
        this.formData = { ...this.formData, treatmentStage: value };
    }

    togglePassword() {
        this.showPassword = !this.showPassword;
    }

    async nextStep() {
        if (!this.validateCurrentStep()) return;

        if (this.currentStep === 2) {
            this.isLoading = true;
            try {
                const exists = await checkEmailExists({ email: this.formData.email });
                if (exists) {
                    this.errorMessage = 'An account with this email already exists. Please sign in or use a different email.';
                    return;
                }
            } catch {
                // Allow progress if the pre-check fails.
            } finally {
                this.isLoading = false;
            }
        }

        this.currentStep += 1;
        this.errorMessage = '';
        this.successMessage = '';
    }

    prevStep() {
        if (this.currentStep > 1) {
            this.currentStep -= 1;
            this.errorMessage = '';
        }
    }

    validateCurrentStep() {
        this.errorMessage = '';

        if (this.currentStep === 1) {
            if (!this.formData.firstName.trim()) {
                this.errorMessage = 'First name is required.';
                return false;
            }
            if (!this.formData.lastName.trim()) {
                this.errorMessage = 'Last name is required.';
                return false;
            }
            if (!this.formData.dateOfBirth) {
                this.errorMessage = 'Date of birth is required.';
                return false;
            }
            if (!this.formData.gender) {
                this.errorMessage = 'Please select your gender.';
                return false;
            }
            if (new Date(this.formData.dateOfBirth) > new Date()) {
                this.errorMessage = 'Date of birth cannot be in the future.';
                return false;
            }
        }

        if (this.currentStep === 2) {
            const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
            if (!this.formData.email || !emailRegex.test(this.formData.email)) {
                this.errorMessage = 'Please enter a valid email address.';
                return false;
            }
            if (!this.formData.phone || this.formData.phone.length < 7) {
                this.errorMessage = 'Please enter a valid mobile number.';
                return false;
            }
            if (!this.formData.addressLine1.trim()) {
                this.errorMessage = 'Address is required.';
                return false;
            }
            if (!this.formData.city.trim()) {
                this.errorMessage = 'City is required.';
                return false;
            }
        }

        if (this.currentStep === 3 && !this.formData.cancerType) {
            this.errorMessage = 'Please select your primary concern.';
            return false;
        }

        if (this.currentStep === 4) {
            if (!this.formData.password) {
                this.errorMessage = 'Password is required.';
                return false;
            }
            if (this.formData.password.length < 8) {
                this.errorMessage = 'Password must be at least 8 characters.';
                return false;
            }
            if (this.passwordStrength < 2) {
                this.errorMessage = 'Please choose a stronger password.';
                return false;
            }
            if (this.formData.password !== this.formData.confirmPassword) {
                this.errorMessage = 'Passwords do not match.';
                return false;
            }
            if (!this.formData.consentTerms) {
                this.errorMessage = 'You must agree to the Terms of Service.';
                return false;
            }
            if (!this.formData.consentHipaa) {
                this.errorMessage = 'You must acknowledge the HIPAA compliance notice.';
                return false;
            }
        }

        return true;
    }

    async handleSubmit() {
        if (!this.validateCurrentStep()) return;

        this.isLoading = true;
        this.errorMessage = '';

        try {
            const payload = {
                firstName: this.formData.firstName,
                lastName: this.formData.lastName,
                dateOfBirth: this.formData.dateOfBirth,
                gender: this.formData.gender,
                bloodGroup: this.formData.bloodGroup,
                nationalId: this.formData.nationalId,
                email: this.formData.email,
                phone: `${this.formData.countryCode}${this.formData.phone}`,
                addressLine1: this.formData.addressLine1,
                city: this.formData.city,
                state: this.formData.state,
                pinCode: this.formData.pinCode,
                emergencyContact: this.formData.emergencyContact,
                cancerType: this.formData.cancerType,
                treatmentStage: this.formData.treatmentStage,
                referredBy: this.formData.referredBy,
                insuranceProvider: this.formData.insuranceProvider,
                policyNumber: this.formData.policyNumber,
                referralSource: this.formData.referralSource,
                password: this.formData.password,
                preferredLanguage: this.formData.preferredLanguage,
                consentMarketing: this.formData.consentMarketing
            };

            const result = await registerPatient({ registrationData: JSON.stringify(payload) });
            if (result && result.success) {
                this.patientId = result.patientId;
                this.isSuccess = true;
            } else {
                this.errorMessage = (result && result.message) || 'Registration failed. Please try again.';
            }
        } catch (error) {
            this.errorMessage = (error && error.body && error.body.message) || 'An unexpected error occurred. Please try again.';
        } finally {
            this.isLoading = false;
        }
    }

    goToLogin() {
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: { name: 'Login' }
        });
    }
}