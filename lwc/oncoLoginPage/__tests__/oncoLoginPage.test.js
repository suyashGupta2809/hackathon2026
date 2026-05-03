import { createElement } from '@lwc/engine-dom';
import OncoLoginPage from 'c/oncoLoginPage';
import loginWithGmail from '@salesforce/apex/OncoLoginController.loginWithGmail';

jest.mock(
    '@salesforce/apex/OncoLoginController.loginWithGmail',
    () => ({
        default: jest.fn()
    }),
    { virtual: true }
);

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('c-onco-login-page', () => {
    afterEach(() => {
        jest.clearAllMocks();

        // The jsdom instance is shared across test cases in a single file so reset the DOM
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('allows non-gmail email addresses to submit to Apex login', async () => {
        loginWithGmail.mockResolvedValue({
            success: false,
            message: 'Invalid password.'
        });

        const element = createElement('c-onco-login-page', {
            is: OncoLoginPage
        });
        document.body.appendChild(element);

        const [emailInput, passwordInput] = element.shadowRoot.querySelectorAll('input');
        emailInput.value = 'patient@example.com';
        emailInput.dispatchEvent(new CustomEvent('change', { detail: {} }));
        passwordInput.value = 'Str0ng@Pass!';
        passwordInput.dispatchEvent(new CustomEvent('change', { detail: {} }));

        element.shadowRoot.querySelector('.btn-signin').click();
        await flushPromises();

        expect(loginWithGmail).toHaveBeenCalledWith({
            gmail: 'patient@example.com',
            password: 'Str0ng@Pass!',
            startUrl: '/s/'
        });
        expect(element.shadowRoot.querySelector('.error-banner').textContent).toContain('Invalid password.');
    });

    it('shows a validation error for malformed email addresses', async () => {
        const element = createElement('c-onco-login-page', {
            is: OncoLoginPage
        });
        document.body.appendChild(element);

        const [emailInput, passwordInput] = element.shadowRoot.querySelectorAll('input');
        emailInput.value = 'invalid-email';
        emailInput.dispatchEvent(new CustomEvent('change', { detail: {} }));
        passwordInput.value = 'Str0ng@Pass!';
        passwordInput.dispatchEvent(new CustomEvent('change', { detail: {} }));

        element.shadowRoot.querySelector('.btn-signin').click();
        await flushPromises();

        expect(loginWithGmail).not.toHaveBeenCalled();
        expect(element.shadowRoot.querySelector('.error-banner').textContent).toContain('Please enter a valid email address.');
    });
});
