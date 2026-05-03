@isTest
private class OncoDoctorDirectoryControllerTest {
    @isTest
    static void testGetDoctorDirectoryReturnsSchedulableDoctors() {
        OperatingHours hours = new OperatingHours(
            Name = 'Doctor Directory Hours',
            TimeZone = 'Indian/Christmas'
        );
        insert hours;

        insert new TimeSlot(
            OperatingHoursId = hours.Id,
            DayOfWeek = 'Monday',
            StartTime = Time.newInstance(9, 0, 0, 0),
            EndTime = Time.newInstance(17, 0, 0, 0),
            Type = 'Normal'
        );

        Account providerAccount = new Account(
            Name = 'Apollo Hospital',
            OperatingHoursId = hours.Id
        );
        insert providerAccount;

        Contact schedulableDoctor = new Contact(
            FirstName = 'Dr.',
            LastName = 'Sharma',
            AccountId = providerAccount.Id,
            Doctor_Rating__c = 4.8,
            Doctor_Specialties__c = 'Breast Cancer;Lung Cancer'
        );
        insert schedulableDoctor;

        Account patientAccount = new Account(Name = 'Test Patient Household');
        insert patientAccount;

        Contact patientContact = new Contact(
            FirstName = 'Test',
            LastName = 'Patient',
            AccountId = patientAccount.Id
        );
        insert patientContact;

        Test.startTest();
        List<OncoDoctorDirectoryController.DoctorRow> rows =
            OncoDoctorDirectoryController.getDoctorDirectory();
        Test.stopTest();

        System.assertEquals(1, rows.size(), 'Only provider-side contacts with operating hours should be returned.');
        System.assertEquals(schedulableDoctor.Id, rows[0].contactId);
        System.assertEquals('Dr. Sharma', rows[0].doctorName);
        System.assertEquals(providerAccount.Id, rows[0].hospitalAccountId);
        System.assertEquals(providerAccount.Name, rows[0].hospitalName);
        System.assertEquals(4.8, rows[0].rating);
        System.assertEquals('4.8', rows[0].ratingLabel);
        System.assertEquals(2, rows[0].specialties.size());
        System.assertEquals('Breast Cancer', rows[0].specialties[0]);
        System.assertEquals('Lung Cancer', rows[0].specialties[1]);
        System.assertEquals('Breast Cancer, Lung Cancer', rows[0].specialtiesLabel);
    }
}