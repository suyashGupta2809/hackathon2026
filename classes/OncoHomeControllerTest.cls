@isTest
private class OncoHomeControllerTest {

    @isTest
    static void testResolveEffectiveAccountIdPrefersIdentityAccount() {
        String resolvedAccountId = OncoHomeController.resolveEffectiveAccountId(
            '001000000000001AAA',
            '001000000000999AAA'
        );

        System.assertEquals(
            '001000000000999AAA',
            resolvedAccountId,
            'The logged-in patient account should take precedence over any caller-supplied record id.'
        );
    }

    @isTest
    static void testResolveEffectiveAccountIdConvertsContactToAccount() {
        Account household = new Account(Name = 'Test Household');
        insert household;

        Contact patientContact = new Contact(
            FirstName = 'Test',
            LastName = 'Patient',
            AccountId = household.Id,
            Email = 'test.patient@example.com'
        );
        insert patientContact;

        String resolvedAccountId = OncoHomeController.resolveEffectiveAccountId(
            patientContact.Id,
            null
        );

        System.assertEquals(
            household.Id,
            resolvedAccountId,
            'A preview-time contact id should resolve back to its parent account id.'
        );
    }

    @isTest
    static void testResolveEffectiveAccountIdAllowsAccountIdsWhenNoIdentityExists() {
        String requestedAccountId = '001000000000123AAA';

        String resolvedAccountId = OncoHomeController.resolveEffectiveAccountId(
            requestedAccountId,
            null
        );

        System.assertEquals(
            requestedAccountId,
            resolvedAccountId,
            'An account id should pass through unchanged when there is no logged-in patient identity.'
        );
    }
}