@isTest
private class OncoLoginControllerTest {

    @isTest
    static void testRejectsInvalidEmailFormat() {
        Test.startTest();
        OncoLoginController.LoginResult result = OncoLoginController.loginWithGmail(
            'not-an-email',
            'Str0ng@Pass!',
            '/s/'
        );
        Test.stopTest();

        System.assertEquals(false, result.success, 'Invalid email input should be rejected.');
        System.assertEquals(
            'Please enter a valid email address.',
            result.message,
            'The controller should return a direct validation message for invalid emails.'
        );
    }

    @isTest
    static void testAllowsNonGmailAddressWhenNoAccountExists() {
        Test.startTest();
        OncoLoginController.LoginResult result = OncoLoginController.loginWithGmail(
            'patient@example.com',
            'Str0ng@Pass!',
            '/s/'
        );
        Test.stopTest();

        System.assertEquals(false, result.success, 'Missing accounts should not authenticate.');
        System.assertEquals(
            'No patient account found for this email address. Please contact support.',
            result.message,
            'Non-Gmail addresses should pass validation and continue to account lookup.'
        );
    }

    @isTest
    static void testRejectsMissingCredentials() {
        Test.startTest();
        OncoLoginController.LoginResult result = OncoLoginController.loginWithGmail(
            '',
            '',
            '/s/'
        );
        Test.stopTest();

        System.assertEquals(false, result.success, 'Blank credentials should not authenticate.');
        System.assertEquals(
            'Email and password are required.',
            result.message,
            'The controller should return a clear validation message when credentials are missing.'
        );
    }

    @isTest
    static void testGuestUsersBypassObjectAccessChecks() {
        System.assertEquals(
            false,
            OncoLoginController.shouldEnforceObjectReadAccess('Guest'),
            'Guest users should bypass object access checks for the public login flow.'
        );
        System.assertEquals(
            true,
            OncoLoginController.shouldEnforceObjectReadAccess('Standard'),
            'Authenticated internal users should continue to enforce object access checks.'
        );
    }
}