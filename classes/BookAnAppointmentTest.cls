@isTest
private class BookAnAppointmentTest {

    @isTest
    static void testCoerceAccountIdConvertsContactToAccount() {
        Account patientAccount = new Account(Name = 'Book Appointment Household');
        insert patientAccount;

        Contact patientContact = new Contact(
            FirstName = 'Test',
            LastName = 'Patient',
            AccountId = patientAccount.Id,
            Email = 'book.patient@example.com'
        );
        insert patientContact;

        System.assertEquals(
            patientAccount.Id,
            BookAnAppointment.coerceAccountId(patientContact.Id)
        );
    }

    @isTest
    static void testBookAppointmentUsesExplicitPatientAccountId() {
        Account patientAccount = new Account(Name = 'Booked Patient');
        insert patientAccount;

        Account providerAccount = new Account(Name = 'Apollo Hospital');
        insert providerAccount;

        Contact providerContact = new Contact(
            FirstName = 'Dr.',
            LastName = 'Sharma',
            AccountId = providerAccount.Id
        );
        insert providerContact;

        BookAnAppointment.AppointmentRequest request = new BookAnAppointment.AppointmentRequest();
        request.accountId = providerAccount.Id;
        request.patientAccountId = patientAccount.Id;
        request.practitionerId = providerContact.Id;

        BookAnAppointment.SelectDate selectedDate = new BookAnAppointment.SelectDate();
        selectedDate.selectDate = Date.today().addDays(7);
        selectedDate.slot = '09:00 AM';
        request.selectedDate = selectedDate;

        Test.startTest();
        List<BookAnAppointment.SlotResponse> response =
            BookAnAppointment.bookAppointment(
                new List<BookAnAppointment.AppointmentRequest>{ request }
            );
        Test.stopTest();

        System.assertEquals(1, response.size());
        System.assert(
            response[0].aSlots.slots[0].result.contains('Appointment booked successfully')
        );

        ServiceAppointment createdAppointment = [
            SELECT ParentRecordId, ContactId, Account__c, Status, Subject
            FROM ServiceAppointment
            WHERE ContactId = :providerContact.Id
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        System.assertEquals(patientAccount.Id, createdAppointment.ParentRecordId);
        System.assertEquals(providerContact.Id, createdAppointment.ContactId);
        System.assertEquals(providerAccount.Id, createdAppointment.Account__c);
        System.assertEquals('Scheduled', createdAppointment.Status);
        System.assertEquals('Doctor Appointment', createdAppointment.Subject);
    }
}
