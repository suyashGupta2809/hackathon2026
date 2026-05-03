/**
 * @description Test class for ServiceAppointmentNotificationService.
 */
@IsTest
public with sharing class ServiceAppointmentNotificationTest {

    @TestSetup
    static void setup() {
        Account hospital = new Account(Name = 'Test Hospital');
        insert hospital;

        Contact doctor = new Contact(
            FirstName = 'Test',
            LastName = 'Doctor',
            Email = 'doctor@example.com',
            AccountId = hospital.Id
        );
        insert doctor;
    }

    @IsTest
    static void testCancel_SendsEmail() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        System.runAs(u) {
            Account hospital = [SELECT Id FROM Account LIMIT 1];
            Contact doctor = [SELECT Id, Email FROM Contact LIMIT 1];

            Case parentCase = new Case(
                Subject = 'Test Case',
                SuppliedEmail = 'case@example.com'
            );
            insert parentCase;

            Datetime startTime = Datetime.now().addDays(1);
            ServiceAppointment sa = new ServiceAppointment(
                Status = 'Scheduled',
                SchedStartTime = startTime,
                EarliestStartTime = startTime.addHours(-2),
                DueDate = startTime.addHours(2),
                ContactId = doctor.Id,
                Account__c = hospital.Id,
                ParentRecordId = parentCase.Id
            );
            insert sa;

            sa.Status = 'Canceled';

            System.Test.startTest();
            update sa;
            System.Test.stopTest();

            System.assert(Limits.getEmailInvocations() > 0, 'Expected email to be sent for cancellation.');
        }
    }

    @IsTest
    static void testReschedule_SendsEmail() {
        User u = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        System.runAs(u) {
            Account hospital = [SELECT Id FROM Account LIMIT 1];
            Contact doctor = [SELECT Id, Email FROM Contact LIMIT 1];

            Datetime startTime = Datetime.now().addDays(2);
            Boolean createdPersonAccount = false;
            Id parentId;

            if (Schema.sObjectType.Account.fields.IsPersonAccount != null) {
                List<RecordType> personTypes = [
                    SELECT Id
                    FROM RecordType
                    WHERE SObjectType = 'Account'
                    AND IsPersonType = true
                    WITH USER_MODE
                    LIMIT 1
                ];
                if (!personTypes.isEmpty()) {
                    Account person = new Account(
                        RecordTypeId = personTypes[0].Id,
                        LastName = 'Patient',
                        PersonEmail = 'person@example.com'
                    );
                    insert person;
                    parentId = person.Id;
                    createdPersonAccount = true;
                }
            }

            if (parentId == null) {
                Case parentCase = new Case(
                    Subject = 'Test Case Reschedule',
                    SuppliedEmail = 'casecontact@example.com'
                );
                insert parentCase;
                parentId = parentCase.Id;
            }

            ServiceAppointment sa = new ServiceAppointment(
                Status = 'Scheduled',
                SchedStartTime = startTime,
                EarliestStartTime = startTime.addHours(-2),
                DueDate = startTime.addHours(2),
                ContactId = doctor.Id,
                Account__c = hospital.Id,
                ParentRecordId = parentId
            );
            insert sa;

            sa.SchedStartTime = startTime.addHours(3);

            System.Test.startTest();
            update sa;
            System.Test.stopTest();

            System.assert(Limits.getEmailInvocations() > 0, 'Expected email to be sent for reschedule.');
            if (!createdPersonAccount) {
                System.assert(true, 'Person Accounts not enabled; fallback to Case path.');
            }
        }
    }
}