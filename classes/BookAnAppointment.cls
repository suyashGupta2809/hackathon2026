public with sharing class BookAnAppointment {
    @InvocableMethod(label='Book Appointment' description='Book an Appointment')
    public static List<SlotResponse> bookAppointment(List<AppointmentRequest> appRequest) {
        List<SlotResponse> slotResponse = new List<SlotResponse>();
        System.debug('appRequest-->' + appRequest);

        if (appRequest.isEmpty()) {
            return slotResponse;
        }

        AppointmentRequest appReq = appRequest[0];

        if (
            appReq.selectedDate == null
            || appReq.selectedDate.selectDate == null
            || String.isBlank(appReq.selectedDate.slot)
            || String.isBlank(appReq.accountId)
            || String.isBlank(appReq.practitionerId)
        ) {
            return slotResponse;
        }

        try {
            String slotStr = appReq.selectedDate.slot.trim();

            List<String> parts = slotStr.split(' ');
            String timePart = parts[0];
            String meridian = parts.size() > 1 ? parts[1] : 'AM';

            List<String> hm = timePart.split(':');
            Integer hour = Integer.valueOf(hm[0]);
            Integer minute = Integer.valueOf(hm[1]);

            if (meridian == 'PM' && hour != 12) {
                hour += 12;
            } else if (meridian == 'AM' && hour == 12) {
                hour = 0;
            }

            Time startTime = Time.newInstance(hour, minute, 0, 0);

            Date selectedDate = appReq.selectedDate.selectDate;
            DateTime startDateTime = DateTime.newInstance(selectedDate, startTime);
            DateTime endDateTime = startDateTime.addMinutes(30);
            Id patientAccountId = resolvePatientAccountId(appReq.patientAccountId);

            if (patientAccountId == null) {
                return buildErrorResponse(
                    'Could not resolve the logged-in patient account for this appointment.',
                    slotResponse
                );
            }

            ServiceAppointment sa = new ServiceAppointment();
            sa.ParentRecordId = patientAccountId;
            sa.ContactId = appReq.practitionerId;
            sa.Account__c = appReq.accountId;
            sa.SchedStartTime = startDateTime;
            sa.SchedEndTime = endDateTime;
            sa.EarliestStartTime = startDateTime;
            sa.DueDate = endDateTime;
            sa.Duration = 0.5;
            sa.DurationType = 'Hours';
            sa.Status = 'Scheduled';
            sa.Subject = 'Doctor Appointment';

            insert sa;

            List<BookingResponse> resList = new List<BookingResponse>();
            BookingResponse res = new BookingResponse();
            res.result = 'Appointment booked successfully for ' + slotStr
                + '. Appointment Id: ' + sa.Id;
            resList.add(res);

            AvailableSlots avSlots = new AvailableSlots();
            avSlots.slots = resList;

            SlotResponse sr = new SlotResponse();
            sr.aSlots = avSlots;
            slotResponse.add(sr);

            System.debug('Final SlotWrappers returned: ' + slotResponse);
            return slotResponse;
        } catch (Exception e) {
            return buildErrorResponse(
                'Error while booking appointment: ' + e.getMessage(),
                slotResponse
            );
        }
    }

    @TestVisible
    private static Id resolvePatientAccountId(String requestedPatientAccountId) {
        Id explicitPatientAccountId = coerceAccountId(requestedPatientAccountId);
        if (explicitPatientAccountId != null) {
            return explicitPatientAccountId;
        }

        return resolveLoggedInPatientAccountId();
    }

    @TestVisible
    private static Id coerceAccountId(String recordId) {
        if (String.isBlank(recordId)) {
            return null;
        }

        String keyPrefix = recordId.length() >= 3
            ? recordId.substring(0, 3)
            : '';

        if (keyPrefix == '001') {
            return (Id) recordId;
        }

        if (keyPrefix == '003') {
            List<Contact> contacts = [
                SELECT AccountId
                FROM Contact
                WHERE Id = :recordId
                LIMIT 1
            ];

            if (!contacts.isEmpty()) {
                return contacts[0].AccountId;
            }
        }

        return null;
    }

    private static Id resolveLoggedInPatientAccountId() {
        try {
            User currentUser = [
                SELECT Id, ContactId, AccountId, Email, Contact.AccountId
                FROM User
                WHERE Id = :UserInfo.getUserId()
                LIMIT 1
            ];

            System.debug('Current User: ' + JSON.serialize(currentUser));

            if (currentUser.AccountId != null) {
                return currentUser.AccountId;
            }

            if (currentUser.ContactId != null && currentUser.Contact != null) {
                return currentUser.Contact.AccountId;
            }

            if (String.isBlank(currentUser.Email)) {
                return null;
            }

            List<Contact> matchingContacts = [
                SELECT AccountId
                FROM Contact
                WHERE Email = :currentUser.Email
                ORDER BY LastModifiedDate DESC
                LIMIT 1
            ];

            if (!matchingContacts.isEmpty()) {
                return matchingContacts[0].AccountId;
            }

            List<Account> matchingPatients = [
                SELECT Id
                FROM Account
                WHERE IsPersonAccount = true
                  AND PersonEmail = :currentUser.Email
                ORDER BY LastModifiedDate DESC
                LIMIT 1
            ];

            return matchingPatients.isEmpty() ? null : matchingPatients[0].Id;
        } catch (Exception e) {
            System.debug('Error fetching user: ' + e.getMessage());
            return null;
        }
    }

    private static List<SlotResponse> buildErrorResponse(
        String errorMessage,
        List<SlotResponse> slotResponse
    ) {
        List<BookingResponse> resList = new List<BookingResponse>();
        BookingResponse res = new BookingResponse();
        res.result = errorMessage;
        resList.add(res);

        AvailableSlots avSlots = new AvailableSlots();
        avSlots.slots = resList;

        SlotResponse sr = new SlotResponse();
        sr.aSlots = avSlots;
        slotResponse.add(sr);
        return slotResponse;
    }

    @JsonAccess(serializable='always' deserializable='always')
    public class AppointmentRequest {
        @InvocableVariable(description='Account Id used to identify the Hospital where the appointment will be booked')
        public String accountId;

        @InvocableVariable(description='Patient person account Id for the logged-in Experience Cloud patient')
        public String patientAccountId;

        @InvocableVariable(description='Practitioner Id used to identify the Doctor for the appointment')
        public String practitionerId;

        @InvocableVariable(description='Selected date provided by the user to book the appointment')
        public SelectDate selectedDate;
    }

    @JsonAccess(serializable='always' deserializable='always')
    public class SelectDate {
        @InvocableVariable
        public Date selectDate;

        @InvocableVariable
        public String slot;
    }

    public class SlotResponse {
        @InvocableVariable
        public AvailableSlots aSlots;
    }

    public class AvailableSlots {
        public List<BookingResponse> slots;
    }

    @JsonAccess(serializable='always' deserializable='always')
    public class BookingResponse {
        @InvocableVariable(description='Represents the booking confirmation result that will be displayed to the user after appointment booking')
        public String result;
    }
}
