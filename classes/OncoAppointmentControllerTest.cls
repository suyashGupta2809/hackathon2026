@isTest
private class OncoAppointmentControllerTest {

    @isTest
    static void testResolveEffectiveAccountIdConvertsContactToAccount() {
        Account patientAccount = new Account(Name = 'Appointment Test Household');
        insert patientAccount;

        Contact patientContact = new Contact(
            FirstName = 'Test',
            LastName = 'Patient',
            AccountId = patientAccount.Id,
            Email = 'appointment.test@example.com'
        );
        insert patientContact;

        Id resolvedAccountId = OncoAppointmentController.resolveEffectiveAccountId(
            patientContact.Id
        );

        System.assertEquals(
            patientAccount.Id,
            resolvedAccountId,
            'A contact id should resolve to the patient account when no logged-in patient identity exists.'
        );
    }

    @isTest
    static void testResolveEffectiveAccountIdAllowsAccountIdsWhenNoIdentityExists() {
        Account patientAccount = new Account(Name = 'Appointment Test Account');
        insert patientAccount;

        Id resolvedAccountId = OncoAppointmentController.resolveEffectiveAccountId(
            patientAccount.Id
        );

        System.assertEquals(
            patientAccount.Id,
            resolvedAccountId,
            'A patient account id should pass through unchanged for preview and admin contexts.'
        );
    }

    @isTest
    static void testParseGmtDateTimeAcceptsUtcInput() {
        DateTime parsedValue = OncoAppointmentController.parseGmtDateTime(
            '2026-05-01 07:45:00'
        );

        System.assertNotEquals(null, parsedValue);
        System.assertEquals(
            DateTime.newInstanceGmt(2026, 5, 1, 7, 45, 0),
            parsedValue,
            'The helper should parse GMT-formatted timestamps used by the reschedule modal.'
        );
    }

    @isTest
    static void testSearchDoctorContactsReturnsBusinessContactOptions() {
        OperatingHours hours = createOperatingHoursForDate(Date.today().addDays(7));
        Account providerAccount = createProviderAccount('Apollo Hospital', hours.Id);

        Contact providerContact = new Contact(
            FirstName = 'Dr.',
            LastName = 'Sharma',
            AccountId = providerAccount.Id
        );
        insert providerContact;

        Test.startTest();
        List<OncoAppointmentController.LookupOption> results =
            OncoAppointmentController.searchDoctorContacts('Sharma', 10);
        Test.stopTest();

        System.assertEquals(1, results.size(), 'The provider contact should be returned.');
        System.assertEquals(providerContact.Id, results[0].id);
        System.assertEquals('Dr. Sharma', results[0].label);
        System.assertEquals(providerAccount.Id, results[0].accountId);
        System.assertEquals(providerAccount.Name, results[0].accountName);
    }

    @isTest
    static void testSearchProviderAccountsReturnsBusinessAccounts() {
        OperatingHours hours = createOperatingHoursForDate(Date.today().addDays(7));
        Account providerAccount = createProviderAccount('Apollo Hospital', hours.Id);

        Test.startTest();
        List<OncoAppointmentController.LookupOption> results =
            OncoAppointmentController.searchProviderAccounts('Apollo', 10);
        Test.stopTest();

        System.assertEquals(1, results.size(), 'The provider account should be returned.');
        System.assertEquals(providerAccount.Id, results[0].id);
        System.assertEquals(providerAccount.Name, results[0].label);
    }

    @isTest
    static void testGetAvailableSlotsFiltersDoctorAndPatientConflicts() {
        Date futureDate = Date.today().addDays(7);
        OperatingHours hours = createOperatingHoursForDate(futureDate);
        Account providerAccount = createProviderAccount('Apollo Hospital', hours.Id);
        Contact doctorContact = createDoctorContact('Sharma', providerAccount.Id);
        Account patientAccount = createPatientAccount('Patient Alpha');
        Account otherPatientAccount = createPatientAccount('Patient Beta');

        Account secondaryProvider = createProviderAccount('Fortis Hospital', hours.Id);
        Contact secondaryDoctor = createDoctorContact('Khan', secondaryProvider.Id);

        createScheduledAppointment(
            otherPatientAccount.Id,
            doctorContact.Id,
            providerAccount.Id,
            DateTime.newInstance(futureDate, Time.newInstance(9, 30, 0, 0))
        );
        createScheduledAppointment(
            patientAccount.Id,
            secondaryDoctor.Id,
            secondaryProvider.Id,
            DateTime.newInstance(futureDate, Time.newInstance(10, 30, 0, 0))
        );

        Test.startTest();
        List<OncoAppointmentController.SlotOption> slots = OncoAppointmentController.getAvailableSlots(
            patientAccount.Id,
            doctorContact.Id,
            providerAccount.Id,
            String.valueOf(futureDate),
            null
        );
        Test.stopTest();

        System.assertEquals(2, slots.size(), 'Only the open 30-minute windows should remain.');
        System.assertEquals(
            DateTime.newInstance(futureDate, Time.newInstance(9, 0, 0, 0)).formatGmt('yyyy-MM-dd HH:mm:ss'),
            slots[0].startTimeGmt
        );
        System.assertEquals(
            DateTime.newInstance(futureDate, Time.newInstance(10, 0, 0, 0)).formatGmt('yyyy-MM-dd HH:mm:ss'),
            slots[1].startTimeGmt
        );
    }

    @isTest
    static void testCreatePatientAppointmentRejectsNonThirtyMinuteDuration() {
        Date futureDate = Date.today().addDays(7);
        OperatingHours hours = createOperatingHoursForDate(futureDate);
        Account providerAccount = createProviderAccount('Apollo Hospital', hours.Id);
        Contact doctorContact = createDoctorContact('Sharma', providerAccount.Id);
        Account patientAccount = createPatientAccount('Patient Gamma');

        try {
            OncoAppointmentController.createPatientAppointment(
                patientAccount.Id,
                doctorContact.Id,
                providerAccount.Id,
                DateTime.newInstance(futureDate, Time.newInstance(9, 0, 0, 0)).formatGmt('yyyy-MM-dd HH:mm:ss'),
                60,
                'Long visit'
            );
            System.assert(false, 'The controller should reject non-30-minute appointment durations.');
        } catch (Exception e) {
            System.assertNotEquals(null, e, 'The controller should throw when duration is not 30 minutes.');
        }
    }

    @isTest
    static void testCreatePatientAppointmentRejectsDoctorOverlap() {
        Date futureDate = Date.today().addDays(7);
        OperatingHours hours = createOperatingHoursForDate(futureDate);
        Account providerAccount = createProviderAccount('Apollo Hospital', hours.Id);
        Contact doctorContact = createDoctorContact('Sharma', providerAccount.Id);
        Account patientAccount = createPatientAccount('Patient Delta');
        Account otherPatientAccount = createPatientAccount('Patient Epsilon');

        createScheduledAppointment(
            otherPatientAccount.Id,
            doctorContact.Id,
            providerAccount.Id,
            DateTime.newInstance(futureDate, Time.newInstance(9, 0, 0, 0))
        );

        try {
            OncoAppointmentController.createPatientAppointment(
                patientAccount.Id,
                doctorContact.Id,
                providerAccount.Id,
                DateTime.newInstance(futureDate, Time.newInstance(9, 0, 0, 0)).formatGmt('yyyy-MM-dd HH:mm:ss'),
                30,
                'Overlap'
            );
            System.assert(false, 'The controller should reject overlapping doctor appointments.');
        } catch (Exception e) {
            System.assertNotEquals(null, e, 'The controller should throw for doctor conflicts.');
        }
    }

    @isTest
    static void testCreatePatientAppointmentRejectsPatientOverlap() {
        Date futureDate = Date.today().addDays(7);
        OperatingHours hours = createOperatingHoursForDate(futureDate);
        Account providerAccount = createProviderAccount('Apollo Hospital', hours.Id);
        Contact doctorContact = createDoctorContact('Sharma', providerAccount.Id);
        Account patientAccount = createPatientAccount('Patient Zeta');

        Account secondaryProvider = createProviderAccount('GTB Hospital', hours.Id);
        Contact secondaryDoctor = createDoctorContact('Verma', secondaryProvider.Id);

        createScheduledAppointment(
            patientAccount.Id,
            secondaryDoctor.Id,
            secondaryProvider.Id,
            DateTime.newInstance(futureDate, Time.newInstance(10, 0, 0, 0))
        );

        try {
            OncoAppointmentController.createPatientAppointment(
                patientAccount.Id,
                doctorContact.Id,
                providerAccount.Id,
                DateTime.newInstance(futureDate, Time.newInstance(10, 0, 0, 0)).formatGmt('yyyy-MM-dd HH:mm:ss'),
                30,
                'Overlap'
            );
            System.assert(false, 'The controller should reject overlapping patient appointments.');
        } catch (Exception e) {
            System.assertNotEquals(null, e, 'The controller should throw for patient conflicts.');
        }
    }

    @isTest
    static void testRescheduleAppointmentRejectsDoctorOverlap() {
        Date futureDate = Date.today().addDays(7);
        OperatingHours hours = createOperatingHoursForDate(futureDate);
        Account providerAccount = createProviderAccount('Apollo Hospital', hours.Id);
        Contact doctorContact = createDoctorContact('Sharma', providerAccount.Id);
        Account patientAccount = createPatientAccount('Patient Eta');
        Account otherPatientAccount = createPatientAccount('Patient Theta');

        ServiceAppointment rescheduledAppointment = createScheduledAppointment(
            patientAccount.Id,
            doctorContact.Id,
            providerAccount.Id,
            DateTime.newInstance(futureDate, Time.newInstance(9, 0, 0, 0))
        );
        createScheduledAppointment(
            otherPatientAccount.Id,
            doctorContact.Id,
            providerAccount.Id,
            DateTime.newInstance(futureDate, Time.newInstance(9, 30, 0, 0))
        );

        try {
            OncoAppointmentController.rescheduleAppointment(
                rescheduledAppointment.Id,
                DateTime.newInstance(futureDate, Time.newInstance(9, 30, 0, 0)).formatGmt('yyyy-MM-dd HH:mm:ss'),
                DateTime.newInstance(futureDate, Time.newInstance(10, 0, 0, 0)).formatGmt('yyyy-MM-dd HH:mm:ss')
            );
            System.assert(false, 'The controller should reject reschedules into conflicting doctor slots.');
        } catch (Exception e) {
            System.assertNotEquals(null, e, 'The controller should throw for reschedule conflicts.');
        }
    }

    private static OperatingHours createOperatingHoursForDate(Date targetDate) {
        OperatingHours hours = new OperatingHours(
            Name = 'Portal Hours ' + String.valueOf(targetDate),
            TimeZone = 'Indian/Christmas'
        );
        insert hours;

        insert new TimeSlot(
            OperatingHoursId = hours.Id,
            DayOfWeek = DateTime.newInstance(
                targetDate,
                Time.newInstance(12, 0, 0, 0)
            ).format('EEEE'),
            StartTime = Time.newInstance(9, 0, 0, 0),
            EndTime = Time.newInstance(11, 0, 0, 0),
            Type = 'Normal'
        );

        return hours;
    }

    private static Account createProviderAccount(String name, Id operatingHoursId) {
        Account providerAccount = new Account(
            Name = name,
            OperatingHoursId = operatingHoursId
        );
        insert providerAccount;
        return providerAccount;
    }

    private static Contact createDoctorContact(String lastName, Id providerAccountId) {
        Contact doctorContact = new Contact(
            FirstName = 'Dr.',
            LastName = lastName,
            AccountId = providerAccountId
        );
        insert doctorContact;
        return doctorContact;
    }

    private static Account createPatientAccount(String name) {
        Account patientAccount = new Account(Name = name);
        insert patientAccount;
        return patientAccount;
    }

    private static ServiceAppointment createScheduledAppointment(
        Id patientAccountId,
        Id doctorContactId,
        Id providerAccountId,
        DateTime startTime
    ) {
        ServiceAppointment appointmentRecord = new ServiceAppointment(
            ParentRecordId = patientAccountId,
            ContactId = doctorContactId,
            Account__c = providerAccountId,
            Status = 'Scheduled',
            SchedStartTime = startTime,
            SchedEndTime = startTime.addMinutes(30),
            EarliestStartTime = startTime,
            DueDate = startTime.addMinutes(30),
            Duration = 0.5,
            DurationType = 'Hours'
        );
        insert appointmentRecord;
        return appointmentRecord;
    }
}