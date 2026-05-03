import { LightningElement, track, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import loginWithGmail from '@salesforce/apex/OncoLoginController.loginWithGmail';
//import basePath from '@salesforce/community/basePath';

export default class OncoLoginPage extends NavigationMixin(LightningElement) {

    // ─── Public Props (configurable in Experience Builder) ──────────────────
    @api startUrl = '/s/';
    @api forgotPasswordUrl = '/s/ForgotPassword';
    @api selfRegisterUrl = '/s/patient-register';
    @api supportUrl = '/s/contact-support';

    // ─── Tracked State ───────────────────────────────────────────────────────
    @track email = '';
    @track password = '';
    @track errorMessage = '';
    @track isLoading = false;
    @track showPassword = false;

    // ─── Computed Props ──────────────────────────────────────────────────────
    get passwordFieldType() {
        return this.showPassword ? 'text' : 'password';
    }

    get signInBtnClass() {
        return this.isLoading ? 'btn-signin btn-loading' : 'btn-signin';
    }

    // ─── Event Handlers ──────────────────────────────────────────────────────
    handleEmail(event) {
        this.email = event.target.value;
        this.errorMessage = '';
    }

    handlePassword(event) {
        this.password = event.target.value;
        this.errorMessage = '';
    }

    togglePassword() {
        this.showPassword = !this.showPassword;
    }

    // ─── Login ───────────────────────────────────────────────────────────────
    handleLogin() {
        if (!this.validateForm()) return;

        this.isLoading = true;
        this.errorMessage = '';

        loginWithGmail({
            gmail: this.email.trim(),
            password: this.password,
            startUrl: this.startUrl
        })
            .then(result => {
                if (result.success) {
                    // Redirect to home page with Person Account context
                    const homeUrl = result.redirectUrl || `/s/?accountId=${result.accountId}`;
                    window.location.href = homeUrl;
                } else {
                    this.errorMessage = result.message || 'Login failed. Please check your credentials.';
                    this.isLoading = false;
                }
            })
            .catch(error => {
                const msg = error?.body?.message || error?.message || '';

                if (
                    msg.includes('Invalid') ||
                    msg.includes('INVALID_LOGIN') ||
                    msg.includes('login attempt has failed') ||
                    msg.includes('username and password are correct')
                ) {
                    this.errorMessage = 'Incorrect email or password. Please try again.';
                } else if (msg.includes('locked')) {
                    this.errorMessage = 'Your account has been locked. Please reset your password.';
                } else if (msg.includes('No patient account found')) {
                    this.errorMessage = 'No patient account found for this email address. Please contact support.';
                } else {
                    this.errorMessage = 'An unexpected error occurred. Please try again or contact support.';
                }
                this.isLoading = false;
            });
    }

    // ─── Register ────────────────────────────────────────────────────────────
    handleRegister() {
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: {
                name: 'Register',
            }

        });
    }

    // ─── Validation ──────────────────────────────────────────────────────────
    validateForm() {
        const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

        if (!this.email || !this.email.trim()) {
            this.errorMessage = 'Please enter your email address.';
            this.focusField('emailInput');
            return false;
        }

        if (!emailRegex.test(this.email.trim().toLowerCase())) {
            this.errorMessage = 'Please enter a valid email address.';
            this.focusField('emailInput');
            return false;
        }

        if (!this.password) {
            this.errorMessage = 'Please enter your password.';
            this.focusField('passwordInput');
            return false;
        }

        if (this.password.length < 6) {
            this.errorMessage = 'Password must be at least 6 characters.';
            this.focusField('passwordInput');
            return false;
        }

        return true;
    }

    // ─── Helpers ─────────────────────────────────────────────────────────────
    focusField(fieldId) {
        const el = this.template.querySelector(`#${fieldId}`);
        if (el) el.focus();
    }

    // ─── Keyboard Enter Support ──────────────────────────────────────────────
    connectedCallback() {
        this.handleKeydown = (event) => {
            if (event.key === 'Enter' && !this.isLoading) {
                this.handleLogin();
            }
        };
        window.addEventListener('keydown', this.handleKeydown);
    }

    disconnectedCallback() {
        window.removeEventListener('keydown', this.handleKeydown);
    }
}