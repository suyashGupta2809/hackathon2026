@isTest
private class BookAppointmentAgentActionTest {

    @isTest
    static void testBookAppointmentsUsesPatientAccountIdInput() {
        Account patientAccount = new Account(Name = 'Agentforce Patient');
        insert patientAccount;

        Account providerAccount = new Account(Name = 'Apollo Hospital');
        insert providerAccount;

        Contact doctorContact = new Contact(
            FirstName = 'Dr.',
            LastName = 'Sharma',
            AccountId = providerAccount.Id
        );
        insert doctorContact;

        BookAppointmentAgentAction.Request requestItem =
            new BookAppointmentAgentAction.Request();
        requestItem.AccountId = providerAccount.Id;
        requestItem.DoctorId = doctorContact.Id;
        requestItem.PatientId = patientAccount.Id;
        requestItem.UserId = UserInfo.getUserId();
        requestItem.DateTimeValue = DateTime.newInstance(2026, 5, 21, 10, 0, 0);

        System.Test.startTest();
        List<BookAppointmentAgentAction.Response> responses =
            BookAppointmentAgentAction.bookAppointments(
                new List<BookAppointmentAgentAction.Request>{ requestItem }
            );
        System.Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assert(
            responses[0].Result.contains('Appointment Booked Successfully')
        );

        ServiceAppointment createdAppointment = [
            SELECT ParentRecordId, ContactId, Account__c, SchedStartTime, SchedEndTime
            FROM ServiceAppointment
            WHERE ContactId = :doctorContact.Id
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        System.assertEquals(patientAccount.Id, createdAppointment.ParentRecordId);
        System.assertEquals(providerAccount.Id, createdAppointment.Account__c);
        System.assertEquals(doctorContact.Id, createdAppointment.ContactId);
        System.assertEquals(
            requestItem.DateTimeValue.addMinutes(-330),
            createdAppointment.SchedStartTime
        );
        System.assertEquals(
            requestItem.DateTimeValue.addMinutes(-300),
            createdAppointment.SchedEndTime
        );
    }

    @isTest
    static void testResolvePatientAccountIdAcceptsContactId() {
        Account patientAccount = new Account(Name = 'Patient Contact Household');
        insert patientAccount;

        Contact patientContact = new Contact(
            FirstName = 'Test',
            LastName = 'Patient',
            AccountId = patientAccount.Id,
            Email = 'patient.contact@example.com'
        );
        insert patientContact;

        System.assertEquals(
            patientAccount.Id,
            BookAppointmentAgentAction.resolvePatientAccountId(
                null,
                patientContact.Id,
                null
            )
        );
    }

    @isTest
    static void testResolvePatientAccountIdAcceptsPatientReferenceText() {
        Account patientAccount = new Account(Name = 'Test Patient17');
        insert patientAccount;

        Contact patientContact = new Contact(
            FirstName = 'Test',
            LastName = 'Patient17',
            AccountId = patientAccount.Id,
            Email = 'test.patient17@example.com'
        );
        insert patientContact;

        System.assertEquals(
            patientAccount.Id,
            BookAppointmentAgentAction.resolvePatientAccountId(
                'Patient 17',
                null,
                null
            )
        );
    }

    @isTest
    static void testBookAppointmentsUsesSessionContactContext() {
        Account patientAccount = new Account(Name = 'Embedded Messaging Patient');
        insert patientAccount;

        Contact patientContact = new Contact(
            FirstName = 'Arun',
            LastName = 'Patient',
            AccountId = patientAccount.Id,
            Email = 'arun.patient@example.com'
        );
        insert patientContact;

        Account providerAccount = new Account(Name = 'Great Western Hospital');
        insert providerAccount;

        Contact doctorContact = new Contact(
            FirstName = 'Dr.',
            LastName = 'Rao',
            AccountId = providerAccount.Id
        );
        insert doctorContact;

        BookAppointmentAgentAction.Request requestItem =
            new BookAppointmentAgentAction.Request();
        requestItem.AccountId = providerAccount.Id;
        requestItem.DoctorId = doctorContact.Id;
        requestItem.ContactId = patientContact.Id;
        requestItem.DateTimeValue = DateTime.newInstance(2026, 5, 22, 11, 30, 0);

        System.Test.startTest();
        List<BookAppointmentAgentAction.Response> responses =
            BookAppointmentAgentAction.bookAppointments(
                new List<BookAppointmentAgentAction.Request>{ requestItem }
            );
        System.Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assert(
            responses[0].Result.contains('Appointment Booked Successfully')
        );

        ServiceAppointment createdAppointment = [
            SELECT ParentRecordId, ContactId, Account__c
            FROM ServiceAppointment
            WHERE ContactId = :doctorContact.Id
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        System.assertEquals(patientAccount.Id, createdAppointment.ParentRecordId);
        System.assertEquals(providerAccount.Id, createdAppointment.Account__c);
    }
}
