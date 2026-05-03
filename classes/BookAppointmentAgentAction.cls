public without sharing class BookAppointmentAgentAction {
    private static final Integer SLOT_DURATION_MINUTES = 30;
    private static final Integer AGENT_INPUT_OFFSET_MINUTES = -330;
    private static final Decimal SLOT_DURATION_HOURS = 0.5;

    @InvocableMethod(
        label='Book Appoinment'
        description='Books a service appointment for the Health Care Support Agentforce planner'
    )
    public static List<Response> bookAppointments(List<Request> requestList) {
        List<Response> responses = new List<Response>();
        if (requestList == null || requestList.isEmpty()) {
            return responses;
        }

        for (Request requestItem : requestList) {
            Response responseItem = new Response();

            try {
                System.debug(LoggingLevel.INFO,
                    'BookAppointmentAgentAction request '
                    + JSON.serialize(requestItem)
                );
                validateRequiredInput(requestItem);

                Id patientAccountId = resolvePatientAccountId(
                    requestItem.PatientId,
                    requestItem.ContactId,
                    requestItem.UserId
                );

                if (patientAccountId == null) {
                    throw new IllegalArgumentException(
                        'Could not resolve the patient account for this appointment. '
                        + 'Pass the patient account/contact id, or the patient name/email.'
                    );
                }

                DateTime scheduledStart = normaliseAppointmentDateTime(
                    requestItem.DateTimeValue
                );
                DateTime scheduledEnd = scheduledStart.addMinutes(
                    SLOT_DURATION_MINUTES
                );

                ServiceAppointment appointmentRecord = new ServiceAppointment();
                appointmentRecord.ParentRecordId = patientAccountId;
                appointmentRecord.Account__c = requestItem.AccountId;
                appointmentRecord.ContactId = requestItem.DoctorId;
                appointmentRecord.SchedStartTime = scheduledStart;
                appointmentRecord.SchedEndTime = scheduledEnd;
                appointmentRecord.EarliestStartTime = scheduledStart;
                appointmentRecord.DueDate = scheduledEnd;
                appointmentRecord.Duration = SLOT_DURATION_HOURS;
                appointmentRecord.DurationType = 'Hours';
                appointmentRecord.Status = 'Scheduled';
                appointmentRecord.Subject = 'Doctor Appointment';

                insert appointmentRecord;

                System.debug(LoggingLevel.INFO,
                    'BookAppointmentAgentAction created ServiceAppointment '
                    + appointmentRecord.Id
                    + ' for patient account '
                    + patientAccountId
                );

                responseItem.Result =
                    'Appointment Booked Successfully. Appointment Id: '
                    + appointmentRecord.Id;
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR,
                    'BookAppointmentAgentAction error: ' + e.getMessage()
                );
                responseItem.Result =
                    'Error while booking appointment: ' + e.getMessage();
            }

            responses.add(responseItem);
        }

        return responses;
    }

    @TestVisible
    private static void validateRequiredInput(Request requestItem) {
        if (requestItem == null) {
            throw new IllegalArgumentException('Booking request is required.');
        }

        if (String.isBlank(requestItem.AccountId)) {
            throw new IllegalArgumentException('AccountId is required.');
        }

        if (String.isBlank(requestItem.DoctorId)) {
            throw new IllegalArgumentException('DoctorId is required.');
        }

        if (requestItem.DateTimeValue == null) {
            throw new IllegalArgumentException('DateTimeValue is required.');
        }
    }

    @TestVisible
    private static DateTime normaliseAppointmentDateTime(DateTime requestedDateTime) {
        if (requestedDateTime == null) {
            return null;
        }

        // Preserve the existing Book_Appoinment flow behavior, which converts
        // the Agentforce-provided local datetime into the stored appointment time.
        return requestedDateTime.addMinutes(AGENT_INPUT_OFFSET_MINUTES);
    }

    @TestVisible
    private static Id resolvePatientAccountId(
        String patientId,
        String contactId,
        String userId
    ) {
        Id patientAccountId = coerceAccountId(patientId);
        if (patientAccountId != null) {
            return patientAccountId;
        }

        patientAccountId = resolveAccountIdFromPatientReference(patientId);
        if (patientAccountId != null) {
            return patientAccountId;
        }

        patientAccountId = coerceAccountId(contactId);
        if (patientAccountId != null) {
            return patientAccountId;
        }

        patientAccountId = resolveAccountIdFromUser(userId);
        if (patientAccountId != null) {
            return patientAccountId;
        }

        return resolveAccountIdFromUser(UserInfo.getUserId());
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

    private static Id resolveAccountIdFromUser(String userId) {
        if (String.isBlank(userId) || !String.valueOf(userId).startsWith('005')) {
            return null;
        }

        List<User> users = [
            SELECT AccountId, ContactId, Email, Contact.AccountId
            FROM User
            WHERE Id = :userId
            LIMIT 1
        ];

        if (users.isEmpty()) {
            return null;
        }

        User userRecord = users[0];

        if (userRecord.AccountId != null) {
            return userRecord.AccountId;
        }

        if (userRecord.ContactId != null && userRecord.Contact != null) {
            return userRecord.Contact.AccountId;
        }

        if (String.isBlank(userRecord.Email)) {
            return null;
        }

        List<Contact> matchingContacts = [
            SELECT AccountId
            FROM Contact
            WHERE Email = :userRecord.Email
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
              AND PersonEmail = :userRecord.Email
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];

        return matchingPatients.isEmpty() ? null : matchingPatients[0].Id;
    }

    @TestVisible
    private static Id resolveAccountIdFromPatientReference(String patientReference) {
        if (String.isBlank(patientReference)) {
            return null;
        }

        String trimmedReference = patientReference.trim();
        String likePattern = '%' + buildReferenceLikePattern(trimmedReference) + '%';
        String normalisedReference = normaliseReferenceValue(trimmedReference);

        List<Contact> contactMatches = [
            SELECT AccountId, Name, Email, Account.Name
            FROM Contact
            WHERE AccountId != null
              AND (
                Email = :trimmedReference
                OR Name LIKE :likePattern
                OR Account.Name LIKE :likePattern
              )
            ORDER BY LastModifiedDate DESC
            LIMIT 10
        ];

        Id bestAccountId;
        Integer bestScore = 0;

        for (Contact contactMatch : contactMatches) {
            Integer score = scoreReferenceMatch(
                normalisedReference,
                new List<String>{
                    contactMatch.Name,
                    contactMatch.Email,
                    contactMatch.Account != null ? contactMatch.Account.Name : null
                }
            );

            if (score > bestScore && contactMatch.AccountId != null) {
                bestScore = score;
                bestAccountId = contactMatch.AccountId;
            }
        }

        List<Account> accountMatches = [
            SELECT Id, Name, PersonEmail
            FROM Account
            WHERE IsPersonAccount = true
              AND (
                PersonEmail = :trimmedReference
                OR Name LIKE :likePattern
              )
            ORDER BY LastModifiedDate DESC
            LIMIT 10
        ];

        for (Account accountMatch : accountMatches) {
            Integer score = scoreReferenceMatch(
                normalisedReference,
                new List<String>{ accountMatch.Name, accountMatch.PersonEmail }
            );

            if (score > bestScore) {
                bestScore = score;
                bestAccountId = accountMatch.Id;
            }
        }

        return bestScore > 0 ? bestAccountId : null;
    }

    private static String buildReferenceLikePattern(String value) {
        if (String.isBlank(value)) {
            return '';
        }

        String patternValue = value.trim().replaceAll('\\s+', '%');
        return patternValue;
    }

    private static Integer scoreReferenceMatch(
        String normalisedReference,
        List<String> candidateValues
    ) {
        if (String.isBlank(normalisedReference) || candidateValues == null) {
            return 0;
        }

        Integer bestScore = 0;

        for (String candidateValue : candidateValues) {
            String normalisedCandidate = normaliseReferenceValue(candidateValue);
            if (String.isBlank(normalisedCandidate)) {
                continue;
            }

            Integer score = 0;
            if (normalisedCandidate == normalisedReference) {
                score = 100;
            } else if (normalisedCandidate.endsWith(normalisedReference)) {
                score = 90;
            } else if (normalisedCandidate.contains(normalisedReference)) {
                score = 75;
            } else if (normalisedReference.contains(normalisedCandidate)) {
                score = 60;
            }

            if (score > bestScore) {
                bestScore = score;
            }
        }

        return bestScore;
    }

    private static String normaliseReferenceValue(String value) {
        if (String.isBlank(value)) {
            return null;
        }

        return value.toLowerCase().replaceAll('[^a-z0-9]', '');
    }

    public class Request {
        @InvocableVariable(required=true description='This is AccountId')
        public String AccountId;

        @InvocableVariable(
            required=true
            description='This variable is use to get schedule date time from user.'
        )
        public DateTime DateTimeValue;

        @InvocableVariable(required=true description='This is doctorId')
        public String DoctorId;

        @InvocableVariable(description='This is PatientId')
        public String PatientId;

        @InvocableVariable(
            description='Messaging end-user ContactId / patient contact context'
        )
        public String ContactId;

        @InvocableVariable(description='Get Current UserId')
        public String UserId;
    }

    public class Response {
        @InvocableVariable(description='This is result of Booking')
        public String Result;
    }
}
