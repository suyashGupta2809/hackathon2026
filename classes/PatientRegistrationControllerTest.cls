/**
 * PatientRegistrationControllerTest
 * Test coverage for PatientRegistrationController
 *
 * Uses @testSetup and mock data to simulate patient registration
 * without touching real org data or sending emails.
 */
@isTest
private class PatientRegistrationControllerTest {

    // ─── Test Data Factory ───────────────────────────────────────────────────
    private static String buildPayload(
        String email,
        String firstName,
        String lastName,
        Boolean includeOptional
    ) {
        Map<String, Object> payload = new Map<String, Object>{
            'firstName'         => firstName,
            'lastName'          => lastName,
            'dateOfBirth'       => '1985-06-15',
            'gender'            => 'Female',
            'bloodGroup'        => 'B+',
            'nationalId'        => 'ABC123456',
            'email'             => email,
            'phone'             => '+919876543210',
            'addressLine1'      => '123 MG Road',
            'city'              => 'Mumbai',
            'state'             => 'Maharashtra',
            'pinCode'           => '400001',
            'emergencyContact'  => 'Ramesh Kumar',
            'cancerType'        => 'Breast Cancer',
            'treatmentStage'    => 'Newly Diagnosed',
            'referredBy'        => 'Dr. Sharma',
            'insuranceProvider' => 'Star Health',
            'policyNumber'      => 'SH-2024-001',
            'referralSource'    => 'Doctor Referral',
            'password'          => 'Str0ng@Pass!',
            'preferredLanguage' => 'English',
            'consentMarketing'  => true
        };
        return JSON.serialize(payload);
    }

    // ─── Test: Successful Registration ──────────────────────────────────────
    @isTest
    static void testSuccessfulRegistration() {
        Test.startTest();
        String payload = buildPayload(
            'patient.test@example.oncoglobal.com',
            'Priya', 'Sharma', true
        );
        PatientRegistrationController.RegistrationResult result =
            PatientRegistrationController.registerPatient(payload);
        Test.stopTest();

        System.assert(result.success, 'Registration should succeed: ' + result.message);
        System.assertNotEquals(null, result.patientId, 'Patient ID should be generated');
        System.assert(result.patientId.startsWith('ONG-'), 'Patient ID should start with ONG-');
    }

    // ─── Test: Duplicate Email ───────────────────────────────────────────────
    @isTest
    static void testDuplicateEmailRejected() {
        // Insert an existing contact with same email
        Contact existing = new Contact(
            FirstName = 'Existing',
            LastName  = 'User',
            Email     = 'duplicate@example.oncoglobal.com'
        );
        insert existing;

        Test.startTest();
        String payload = buildPayload(
            'duplicate@example.oncoglobal.com',
            'Another', 'User', true
        );
        PatientRegistrationController.RegistrationResult result =
            PatientRegistrationController.registerPatient(payload);
        Test.stopTest();

        System.assertEquals(false, result.success, 'Should reject duplicate email');
        System.assert(result.message.contains('already exists'), 'Message should mention duplicate');
    }

    // ─── Test: checkEmailExists ──────────────────────────────────────────────
    @isTest
    static void testCheckEmailExists() {
        Contact c = new Contact(
            FirstName = 'Test', LastName = 'Patient',
            Email = 'exists@test.com'
        );
        insert c;

        Test.startTest();
        Boolean exists    = PatientRegistrationController.checkEmailExists('exists@test.com');
        Boolean notExists = PatientRegistrationController.checkEmailExists('nothere@test.com');
        Boolean blank     = PatientRegistrationController.checkEmailExists('');
        Test.stopTest();

        System.assertEquals(true,  exists,    'Should find existing email');
        System.assertEquals(false, notExists,  'Should not find missing email');
        System.assertEquals(false, blank,      'Blank email should return false');
    }

    // ─── Test: Missing Required Field ───────────────────────────────────────
    @isTest
    static void testMissingRequiredField() {
        Map<String, Object> payload = new Map<String, Object>{
            'firstName'   => '',  // intentionally blank
            'lastName'    => 'Kumar',
            'email'       => 'nofirstname@test.com',
            'phone'       => '+911234567890',
            'cancerType'  => 'Lung Cancer',
            'password'    => 'Str0ng@Pass!'
        };

        Test.startTest();
        PatientRegistrationController.RegistrationResult result =
            PatientRegistrationController.registerPatient(JSON.serialize(payload));
        Test.stopTest();

        System.assertEquals(false, result.success, 'Should fail without first name');
    }

    // ─── Test: Invalid Email Format ─────────────────────────────────────────
    @isTest
    static void testInvalidEmailFormat() {
        String payload = buildPayload(
            'not-an-email-address',
            'Rahul', 'Verma', false
        );

        Test.startTest();
        PatientRegistrationController.RegistrationResult result =
            PatientRegistrationController.registerPatient(payload);
        Test.stopTest();

        System.assertEquals(false, result.success, 'Should reject invalid email');
    }

    // ─── Test: Patient ID Format ─────────────────────────────────────────────
    @isTest
    static void testPatientIdFormat() {
        Test.startTest();
        String payload = buildPayload(
            'format.test@oncoglobal.example',
            'Ananya', 'Singh', false
        );
        PatientRegistrationController.RegistrationResult result =
            PatientRegistrationController.registerPatient(payload);
        Test.stopTest();

        if (result.success) {
            String year = String.valueOf(System.today().year());
            System.assert(
                result.patientId.startsWith('ONG-' + year + '-'),
                'Patient ID format: ' + result.patientId
            );
        }
    }
}