/**
 * OncoAppointmentController
 *
 * Apex back-end for the oncoAppointmentList LWC.
 */
public with sharing class OncoAppointmentController {
    private static final Integer SLOT_DURATION_MINUTES = 30;
    private static final Decimal SLOT_DURATION_HOURS = 0.5;

    public class AppointmentRow {
        @AuraEnabled public String Id;
        @AuraEnabled public String AppointmentNumber;
        @AuraEnabled public String Status;
        @AuraEnabled public String Subject;
        @AuraEnabled public String SchedStartTime;
        @AuraEnabled public String SchedEndTime;
        @AuraEnabled public String ServiceTerritoryName;
        @AuraEnabled public String ContactName;
        @AuraEnabled public String ProviderAccountName;
        @AuraEnabled public String ContactId;
        @AuraEnabled public String ProviderAccountId;
    }

    public class LookupOption {
        @AuraEnabled public String id;
        @AuraEnabled public String label;
        @AuraEnabled public String caption;
        @AuraEnabled public String accountId;
        @AuraEnabled public String accountName;
    }

    public class SlotOption {
        @AuraEnabled public String startTimeGmt;
        @AuraEnabled public String endTimeGmt;
        @AuraEnabled public String label;
    }

    @AuraEnabled(cacheable=true)
    public static List<AppointmentRow> getUpcomingAppointments(
        String contactId,
        Integer maxRows
    ) {
        return getPatientAppointments(contactId, maxRows, false);
    }

    @AuraEnabled(cacheable=true)
    public static List<AppointmentRow> getPatientAppointments(
        String contactId,
        Integer maxRows,
        Boolean includeHistory
    ) {
        Id accountId = resolveEffectiveAccountId(contactId);
        if (accountId == null) {
            return new List<AppointmentRow>();
        }

        Boolean loadHistory = includeHistory == true;
        Integer lim;
        if (maxRows != null && maxRows > 0) {
            lim = maxRows;
        } else {
            lim = loadHistory ? 50 : 3;
        }

        AppointmentAccess appointmentAccess = new AppointmentAccess();
        List<ServiceAppointment> saList = loadHistory
            ? appointmentAccess.fetchAppointments(accountId, lim)
            : appointmentAccess.fetchUpcomingAppointments(accountId, lim, System.now());

        return buildAppointmentRows(saList);
    }

    @AuraEnabled(cacheable=true)
    public static List<LookupOption> searchDoctorContacts(String searchTerm, Integer maxRows) {
        Integer safeLimit = normaliseResultLimit(maxRows, 8, 20);
        AppointmentAccess appointmentAccess = new AppointmentAccess();
        List<Contact> doctorContacts = appointmentAccess.fetchDoctorContacts(
            searchTerm,
            safeLimit
        );

        List<LookupOption> options = new List<LookupOption>();
        for (Contact doctorContact : doctorContacts) {
            LookupOption option = new LookupOption();
            option.id = doctorContact.Id;
            option.label = doctorContact.Name;
            option.caption = doctorContact.Account != null ? doctorContact.Account.Name : null;
            option.accountId = doctorContact.AccountId;
            option.accountName = doctorContact.Account != null ? doctorContact.Account.Name : null;
            options.add(option);
        }

        return options;
    }

    @AuraEnabled(cacheable=true)
    public static List<LookupOption> searchProviderAccounts(String searchTerm, Integer maxRows) {
        Integer safeLimit = normaliseResultLimit(maxRows, 8, 20);
        AppointmentAccess appointmentAccess = new AppointmentAccess();
        List<Account> providerAccounts = appointmentAccess.fetchProviderAccounts(
            searchTerm,
            safeLimit
        );

        List<LookupOption> options = new List<LookupOption>();
        for (Account providerAccount : providerAccounts) {
            LookupOption option = new LookupOption();
            option.id = providerAccount.Id;
            option.label = providerAccount.Name;
            option.caption = 'Provider account';
            option.accountId = providerAccount.Id;
            option.accountName = providerAccount.Name;
            options.add(option);
        }

        return options;
    }

    @AuraEnabled(cacheable=true)
    public static List<SlotOption> getAvailableSlots(
        String patientLookupId,
        String doctorContactId,
        String providerAccountId,
        String appointmentDateIso,
        String excludeAppointmentId
    ) {
        Id patientAccountId = resolveEffectiveAccountId(patientLookupId);
        if (patientAccountId == null) {
            throw new AuraHandledException('Patient account context could not be resolved.');
        }

        if (String.isBlank(doctorContactId)) {
            throw new AuraHandledException('Choose a doctor before loading available slots.');
        }

        Date appointmentDate = parseDateValue(appointmentDateIso);
        if (appointmentDate == null) {
            throw new AuraHandledException('Choose a valid appointment date.');
        }

        AppointmentAccess appointmentAccess = new AppointmentAccess();
        Contact providerContact = appointmentAccess.fetchDoctorContactById(doctorContactId);
        if (providerContact == null) {
            throw new AuraHandledException('Choose a valid doctor contact.');
        }

        Id effectiveProviderAccountId = !String.isBlank(providerAccountId)
            ? appointmentAccess.fetchProviderAccountId(providerAccountId)
            : providerContact.AccountId;

        if (effectiveProviderAccountId == null) {
            throw new AuraHandledException('Choose a valid provider account.');
        }

        Account providerAccount = appointmentAccess.fetchProviderAccountById(effectiveProviderAccountId);
        if (providerAccount == null || providerAccount.OperatingHoursId == null) {
            throw new AuraHandledException(
                'No operating hours are configured for this doctor yet.'
            );
        }

        List<TimeSlot> operatingWindows = appointmentAccess.fetchOperatingHourSlots(
            providerAccount.OperatingHoursId,
            resolveDayOfWeek(appointmentDate)
        );
        if (operatingWindows.isEmpty()) {
            throw new AuraHandledException(
                'No working hours are configured for the selected date.'
            );
        }

        DateTime dayStart = DateTime.newInstance(appointmentDate, Time.newInstance(0, 0, 0, 0));
        DateTime dayEnd = dayStart.addDays(1);
        List<ServiceAppointment> doctorBusyAppointments = appointmentAccess.fetchBlockingDoctorAppointments(
            providerContact.Id,
            dayStart,
            dayEnd,
            excludeAppointmentId
        );
        List<ServiceAppointment> patientBusyAppointments = appointmentAccess.fetchBlockingPatientAppointments(
            patientAccountId,
            dayStart,
            dayEnd,
            excludeAppointmentId
        );

        List<SlotOption> slots = new List<SlotOption>();
        for (TimeSlot operatingWindow : operatingWindows) {
            DateTime windowStart = DateTime.newInstance(appointmentDate, operatingWindow.StartTime);
            DateTime windowEnd = DateTime.newInstance(appointmentDate, operatingWindow.EndTime);

            if (windowEnd <= windowStart) {
                continue;
            }

            DateTime slotStart = windowStart;
            while (slotStart.addMinutes(SLOT_DURATION_MINUTES) <= windowEnd) {
                DateTime slotEnd = slotStart.addMinutes(SLOT_DURATION_MINUTES);

                if (
                    slotStart > System.now() &&
                    !overlapsExistingAppointment(doctorBusyAppointments, slotStart, slotEnd) &&
                    !overlapsExistingAppointment(patientBusyAppointments, slotStart, slotEnd)
                ) {
                    SlotOption option = new SlotOption();
                    option.startTimeGmt = formatGmtDateTime(slotStart);
                    option.endTimeGmt = formatGmtDateTime(slotEnd);
                    option.label = formatSlotLabel(slotStart, slotEnd);
                    slots.add(option);
                }

                slotStart = slotStart.addMinutes(SLOT_DURATION_MINUTES);
            }
        }

        return slots;
    }

    @AuraEnabled
    public static String createPatientAppointment(
        String patientLookupId,
        String doctorContactId,
        String providerAccountId,
        String schedStartTimeGmt,
        Integer durationMinutes,
        String description
    ) {
        Id patientAccountId = resolveEffectiveAccountId(patientLookupId);
        if (patientAccountId == null) {
            throw new AuraHandledException('Patient account context could not be resolved.');
        }

        if (String.isBlank(doctorContactId)) {
            throw new AuraHandledException('Choose a doctor before saving the appointment.');
        }

        if (durationMinutes != SLOT_DURATION_MINUTES) {
            throw new AuraHandledException('Appointments must be booked in 30-minute slots.');
        }

        DateTime scheduledStart = parseGmtDateTime(schedStartTimeGmt);
        if (scheduledStart == null) {
            throw new AuraHandledException('Choose a valid appointment date and time.');
        }

        if (scheduledStart <= System.now()) {
            throw new AuraHandledException('Choose a future appointment time.');
        }

        AppointmentAccess appointmentAccess = new AppointmentAccess();
        Contact providerContact = appointmentAccess.fetchDoctorContactById(doctorContactId);
        if (providerContact == null) {
            throw new AuraHandledException('Choose a valid doctor contact.');
        }

        Id effectiveProviderAccountId = !String.isBlank(providerAccountId)
            ? appointmentAccess.fetchProviderAccountId(providerAccountId)
            : providerContact.AccountId;

        if (effectiveProviderAccountId == null) {
            throw new AuraHandledException('Choose a valid provider account.');
        }

        DateTime scheduledEnd = scheduledStart.addMinutes(durationMinutes);
        validateAppointmentRequest(
            patientAccountId,
            providerContact.Id,
            effectiveProviderAccountId,
            scheduledStart,
            scheduledEnd,
            null
        );

        try {
            return appointmentAccess.insertPatientAppointment(
                patientAccountId,
                providerContact,
                effectiveProviderAccountId,
                scheduledStart,
                scheduledEnd,
                SLOT_DURATION_HOURS,
                description
            );
        } catch (DmlException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @TestVisible
    private static Id resolveEffectiveAccountId(String patientLookupId) {
        Id identityAccountId = resolveLoggedInAccountId();
        if (identityAccountId != null) {
            return identityAccountId;
        }

        if (String.isBlank(patientLookupId)) {
            patientLookupId = resolveLoggedInContactId();
        }

        return coerceAccountId(patientLookupId);
    }

    @AuraEnabled
    public static void cancelAppointment(String appointmentId) {
        if (String.isBlank(appointmentId)) {
            throw new AuraHandledException('appointmentId is required.');
        }

        Id scopedAccountId = resolveEffectiveAccountId(null);
        AppointmentAccess appointmentAccess = new AppointmentAccess();
        ServiceAppointment sa =
            scopedAccountId == null
                ? appointmentAccess.fetchAppointmentById(appointmentId)
                : appointmentAccess.fetchAppointmentForAccount(scopedAccountId, appointmentId);

        if (sa == null) {
            throw new AuraHandledException('Appointment not found for this patient.');
        }

        try {
            appointmentAccess.updateAppointmentStatus(sa.Id, 'Cancelled');
        } catch (DmlException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static void rescheduleAppointment(
        String appointmentId,
        String schedStartTimeGmt,
        String schedEndTimeGmt
    ) {
        if (String.isBlank(appointmentId)) {
            throw new AuraHandledException('appointmentId is required.');
        }

        DateTime newStart = parseGmtDateTime(schedStartTimeGmt);
        DateTime newEnd = parseGmtDateTime(schedEndTimeGmt);

        if (newStart == null || newEnd == null) {
            throw new AuraHandledException('Enter a valid appointment date and time.');
        }

        if (newStart <= System.now()) {
            throw new AuraHandledException('Choose a future appointment time.');
        }

        if (newEnd == null || newEnd.getTime() - newStart.getTime() != SLOT_DURATION_MINUTES * 60 * 1000) {
            throw new AuraHandledException('Appointments must stay in 30-minute slots.');
        }

        Id scopedAccountId = resolveEffectiveAccountId(null);
        AppointmentAccess appointmentAccess = new AppointmentAccess();
        ServiceAppointment sa =
            scopedAccountId == null
                ? appointmentAccess.fetchAppointmentById(appointmentId)
                : appointmentAccess.fetchAppointmentForAccount(scopedAccountId, appointmentId);

        if (sa == null) {
            throw new AuraHandledException('Appointment not found for this patient.');
        }

        Id effectiveProviderAccountId = sa.Account__c != null ? sa.Account__c : sa.Contact.AccountId;
        validateAppointmentRequest(
            scopedAccountId != null ? scopedAccountId : sa.ParentRecordId,
            sa.ContactId,
            effectiveProviderAccountId,
            newStart,
            newEnd,
            sa.Id
        );

        try {
            appointmentAccess.rescheduleAppointment(sa.Id, newStart, newEnd);
        } catch (DmlException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @TestVisible
    private static Id coerceAccountId(String patientLookupId) {
        if (String.isBlank(patientLookupId)) {
            return null;
        }

        String keyPrefix = patientLookupId.length() >= 3
            ? patientLookupId.substring(0, 3)
            : '';

        if (keyPrefix == '001') {
            return (Id) patientLookupId;
        }

        if (keyPrefix == '003') {
            List<Contact> contacts = [
                SELECT AccountId
                FROM Contact
                WHERE Id = :patientLookupId
                LIMIT 1
            ];

            if (!contacts.isEmpty()) {
                return contacts[0].AccountId;
            }
        }

        return null;
    }

    private static Id resolveLoggedInAccountId() {
        User userRecord = [
            SELECT AccountId, ContactId, Email, Contact.AccountId
            FROM User
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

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

    private static String resolveLoggedInContactId() {
        User userRecord = [
            SELECT ContactId, Email
            FROM User
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

        if (userRecord.ContactId != null) {
            return userRecord.ContactId;
        }

        if (String.isBlank(userRecord.Email)) {
            return null;
        }

        List<Contact> matchingContacts = [
            SELECT Id
            FROM Contact
            WHERE Email = :userRecord.Email
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];

        if (!matchingContacts.isEmpty()) {
            return matchingContacts[0].Id;
        }

        List<Account> matchingPatients = [
            SELECT PersonContactId
            FROM Account
            WHERE IsPersonAccount = true
              AND PersonEmail = :userRecord.Email
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];

        return matchingPatients.isEmpty() ? null : matchingPatients[0].PersonContactId;
    }

    @TestVisible
    private static DateTime parseGmtDateTime(String value) {
        if (String.isBlank(value)) {
            return null;
        }

        try {
            return DateTime.valueOfGmt(value.trim());
        } catch (Exception e) {
            return null;
        }
    }

    @TestVisible
    private static Date parseDateValue(String value) {
        if (String.isBlank(value)) {
            return null;
        }

        try {
            return Date.valueOf(value.trim());
        } catch (Exception e) {
            return null;
        }
    }

    private static void validateAppointmentRequest(
        Id patientAccountId,
        Id doctorContactId,
        Id providerAccountId,
        DateTime requestedStart,
        DateTime requestedEnd,
        String excludeAppointmentId
    ) {
        if (requestedStart == null || requestedEnd == null) {
            throw new AuraHandledException('Choose a valid appointment date and time.');
        }

        if (requestedEnd.getTime() - requestedStart.getTime() != SLOT_DURATION_MINUTES * 60 * 1000) {
            throw new AuraHandledException('Appointments must stay in 30-minute slots.');
        }

        if (
            Math.mod(requestedStart.minute(), SLOT_DURATION_MINUTES) != 0 ||
            requestedStart.second() != 0
        ) {
            throw new AuraHandledException('Appointments must start on a 30-minute boundary.');
        }

        AppointmentAccess appointmentAccess = new AppointmentAccess();
        Account providerAccount = appointmentAccess.fetchProviderAccountById(providerAccountId);
        if (providerAccount == null || providerAccount.OperatingHoursId == null) {
            throw new AuraHandledException('No operating hours are configured for this doctor yet.');
        }

        if (
            !appointmentAccess.isWithinOperatingHours(
                providerAccount.OperatingHoursId,
                requestedStart,
                requestedEnd
            )
        ) {
            throw new AuraHandledException(
                'Choose a slot that falls within the doctor\'s working hours.'
            );
        }

        if (
            appointmentAccess.hasDoctorConflict(
                doctorContactId,
                requestedStart,
                requestedEnd,
                excludeAppointmentId
            )
        ) {
            throw new AuraHandledException(
                'This doctor already has another appointment in that time slot.'
            );
        }

        if (
            appointmentAccess.hasPatientConflict(
                patientAccountId,
                requestedStart,
                requestedEnd,
                excludeAppointmentId
            )
        ) {
            throw new AuraHandledException(
                'This patient already has another appointment in that time slot.'
            );
        }
    }

    private static Boolean overlapsExistingAppointment(
        List<ServiceAppointment> appointments,
        DateTime slotStart,
        DateTime slotEnd
    ) {
        for (ServiceAppointment appointmentRecord : appointments) {
            if (
                appointmentRecord.SchedStartTime != null &&
                appointmentRecord.SchedEndTime != null &&
                appointmentRecord.SchedStartTime < slotEnd &&
                appointmentRecord.SchedEndTime > slotStart
            ) {
                return true;
            }
        }

        return false;
    }

    private static String resolveDayOfWeek(Date targetDate) {
        return DateTime.newInstance(
            targetDate,
            Time.newInstance(12, 0, 0, 0)
        ).format('EEEE');
    }

    private static String formatGmtDateTime(DateTime value) {
        return value == null ? null : value.formatGmt('yyyy-MM-dd HH:mm:ss');
    }

    private static String formatSlotLabel(DateTime slotStart, DateTime slotEnd) {
        return slotStart.format('h:mm a') + ' - ' + slotEnd.format('h:mm a');
    }

    private static List<AppointmentRow> buildAppointmentRows(List<ServiceAppointment> saList) {
        List<AppointmentRow> rows = new List<AppointmentRow>();
        for (ServiceAppointment sa : saList) {
            AppointmentRow row = new AppointmentRow();
            row.Id = sa.Id;
            row.AppointmentNumber = sa.AppointmentNumber;
            row.Status = sa.Status;
            row.Subject = sa.Subject;
            row.SchedStartTime =
                sa.SchedStartTime != null ? String.valueOf(sa.SchedStartTime) : null;
            row.SchedEndTime =
                sa.SchedEndTime != null ? String.valueOf(sa.SchedEndTime) : null;
            row.ServiceTerritoryName = sa.ServiceTerritory?.Name;
            row.ContactName = sa.Contact != null ? sa.Contact.Name : null;
            row.ProviderAccountName = sa.Account__r != null ? sa.Account__r.Name : null;
            row.ContactId = sa.ContactId;
            row.ProviderAccountId = sa.Account__c;
            rows.add(row);
        }

        return rows;
    }

    private static Integer normaliseResultLimit(
        Integer requestedLimit,
        Integer defaultLimit,
        Integer hardCap
    ) {
        Integer safeDefault = defaultLimit != null && defaultLimit > 0 ? defaultLimit : 8;
        Integer safeCap = hardCap != null && hardCap > 0 ? hardCap : safeDefault;
        Integer desiredLimit = requestedLimit != null && requestedLimit > 0
            ? requestedLimit
            : safeDefault;
        return Math.min(desiredLimit, safeCap);
    }

    private without sharing class AppointmentAccess {
        String insertPatientAppointment(
            Id patientAccountId,
            Contact providerContact,
            Id providerAccountId,
            DateTime scheduledStart,
            DateTime scheduledEnd,
            Decimal durationHours,
            String description
        ) {
            ServiceAppointment appointmentRecord = new ServiceAppointment();
            appointmentRecord.ParentRecordId = patientAccountId;
            appointmentRecord.ContactId = providerContact.Id;
            appointmentRecord.Account__c = providerAccountId;
            appointmentRecord.Status = 'Scheduled';
            appointmentRecord.SchedStartTime = scheduledStart;
            appointmentRecord.SchedEndTime = scheduledEnd;
            appointmentRecord.EarliestStartTime = scheduledStart;
            appointmentRecord.DueDate = scheduledEnd;
            appointmentRecord.Duration = durationHours;
            appointmentRecord.DurationType = 'Hours';

            if (!String.isBlank(description)) {
                appointmentRecord.Description = description.trim();
            }

            insert appointmentRecord;
            return appointmentRecord.Id;
        }

        Account fetchProviderAccountById(Id accountId) {
            List<Account> matches = [
                SELECT Id, Name, OperatingHoursId
                FROM Account
                WHERE Id = :accountId
                LIMIT 1
            ];

            return matches.isEmpty() ? null : matches[0];
        }

        List<Contact> fetchDoctorContacts(String searchTerm, Integer limitRows) {
            Integer safeLimit = (limitRows != null && limitRows > 0) ? limitRows : 8;
            String trimmedTerm = String.isBlank(searchTerm) ? null : '%' + searchTerm.trim() + '%';

            if (trimmedTerm == null) {
                return [
                    SELECT Id, Name, AccountId, Account.Name
                    FROM Contact
                    WHERE AccountId != null
                      AND Account.IsPersonAccount = false
                      AND Account.OperatingHoursId != null
                    ORDER BY Name
                    LIMIT :safeLimit
                ];
            }

            return [
                SELECT Id, Name, AccountId, Account.Name
                FROM Contact
                WHERE AccountId != null
                  AND Account.IsPersonAccount = false
                  AND Account.OperatingHoursId != null
                  AND Name LIKE :trimmedTerm
                ORDER BY Name
                LIMIT :safeLimit
            ];
        }

        List<Account> fetchProviderAccounts(String searchTerm, Integer limitRows) {
            Integer safeLimit = (limitRows != null && limitRows > 0) ? limitRows : 8;
            String trimmedTerm = String.isBlank(searchTerm) ? null : '%' + searchTerm.trim() + '%';

            if (trimmedTerm == null) {
                return [
                    SELECT Id, Name
                    FROM Account
                    WHERE IsPersonAccount = false
                      AND OperatingHoursId != null
                    ORDER BY Name
                    LIMIT :safeLimit
                ];
            }

            return [
                SELECT Id, Name
                FROM Account
                WHERE IsPersonAccount = false
                  AND OperatingHoursId != null
                  AND Name LIKE :trimmedTerm
                ORDER BY Name
                LIMIT :safeLimit
            ];
        }

        Contact fetchDoctorContactById(String contactId) {
            List<Contact> matches = [
                SELECT Id, Name, AccountId, Account.Name, Account.IsPersonAccount
                FROM Contact
                WHERE Id = :contactId
                  AND AccountId != null
                LIMIT 1
            ];

            if (matches.isEmpty()) {
                return null;
            }

            Contact providerContact = matches[0];
            if (providerContact.Account == null || providerContact.Account.IsPersonAccount) {
                return null;
            }

            return providerContact;
        }

        Id fetchProviderAccountId(String accountId) {
            List<Account> matches = [
                SELECT Id
                FROM Account
                WHERE Id = :accountId
                  AND IsPersonAccount = false
                LIMIT 1
            ];

            return matches.isEmpty() ? null : matches[0].Id;
        }

        void updateAppointmentStatus(Id appointmentId, String nextStatus) {
            ServiceAppointment appointmentRecord = new ServiceAppointment(
                Id = appointmentId,
                Status = nextStatus
            );
            update appointmentRecord;
        }

        void rescheduleAppointment(Id appointmentId, DateTime newStart, DateTime newEnd) {
            ServiceAppointment appointmentRecord = new ServiceAppointment(
                Id = appointmentId,
                SchedStartTime = newStart,
                SchedEndTime = newEnd,
                EarliestStartTime = newStart,
                DueDate = newEnd,
                Duration = SLOT_DURATION_HOURS,
                DurationType = 'Hours'
            );
            update appointmentRecord;
        }

        List<TimeSlot> fetchOperatingHourSlots(Id operatingHoursId, String dayOfWeek) {
            if (operatingHoursId == null || String.isBlank(dayOfWeek)) {
                return new List<TimeSlot>();
            }

            return [
                SELECT Id, DayOfWeek, StartTime, EndTime, Type
                FROM TimeSlot
                WHERE OperatingHoursId = :operatingHoursId
                  AND DayOfWeek = :dayOfWeek
                  AND Type = 'Normal'
                ORDER BY StartTime ASC
            ];
        }

        Boolean isWithinOperatingHours(
            Id operatingHoursId,
            DateTime requestedStart,
            DateTime requestedEnd
        ) {
            Date requestDate = requestedStart.date();
            List<TimeSlot> operatingWindows = fetchOperatingHourSlots(
                operatingHoursId,
                resolveDayOfWeek(requestDate)
            );

            for (TimeSlot operatingWindow : operatingWindows) {
                DateTime windowStart = DateTime.newInstance(requestDate, operatingWindow.StartTime);
                DateTime windowEnd = DateTime.newInstance(requestDate, operatingWindow.EndTime);
                if (windowEnd > windowStart && requestedStart >= windowStart && requestedEnd <= windowEnd) {
                    return true;
                }
            }

            return false;
        }

        Boolean hasDoctorConflict(
            Id doctorContactId,
            DateTime requestedStart,
            DateTime requestedEnd,
            String excludeAppointmentId
        ) {
            return !fetchBlockingDoctorAppointments(
                doctorContactId,
                requestedStart,
                requestedEnd,
                excludeAppointmentId
            ).isEmpty();
        }

        Boolean hasPatientConflict(
            Id patientAccountId,
            DateTime requestedStart,
            DateTime requestedEnd,
            String excludeAppointmentId
        ) {
            return !fetchBlockingPatientAppointments(
                patientAccountId,
                requestedStart,
                requestedEnd,
                excludeAppointmentId
            ).isEmpty();
        }

        List<ServiceAppointment> fetchBlockingDoctorAppointments(
            Id doctorContactId,
            DateTime requestedStart,
            DateTime requestedEnd,
            String excludeAppointmentId
        ) {
            if (doctorContactId == null) {
                return new List<ServiceAppointment>();
            }

            if (String.isBlank(excludeAppointmentId)) {
                return [
                    SELECT Id, SchedStartTime, SchedEndTime
                    FROM ServiceAppointment
                    WHERE ContactId = :doctorContactId
                      AND SchedStartTime != null
                      AND SchedEndTime != null
                      AND SchedStartTime < :requestedEnd
                      AND SchedEndTime > :requestedStart
                      AND Status NOT IN ('Cancelled', 'Canceled', 'Completed')
                ];
            }

            return [
                SELECT Id, SchedStartTime, SchedEndTime
                FROM ServiceAppointment
                WHERE ContactId = :doctorContactId
                  AND SchedStartTime != null
                  AND SchedEndTime != null
                  AND SchedStartTime < :requestedEnd
                  AND SchedEndTime > :requestedStart
                  AND Status NOT IN ('Cancelled', 'Canceled', 'Completed')
                  AND Id != :excludeAppointmentId
            ];
        }

        List<ServiceAppointment> fetchBlockingPatientAppointments(
            Id patientAccountId,
            DateTime requestedStart,
            DateTime requestedEnd,
            String excludeAppointmentId
        ) {
            if (patientAccountId == null) {
                return new List<ServiceAppointment>();
            }

            if (String.isBlank(excludeAppointmentId)) {
                return [
                    SELECT Id, SchedStartTime, SchedEndTime
                    FROM ServiceAppointment
                    WHERE (ParentRecordId = :patientAccountId OR AccountId = :patientAccountId)
                      AND SchedStartTime != null
                      AND SchedEndTime != null
                      AND SchedStartTime < :requestedEnd
                      AND SchedEndTime > :requestedStart
                      AND Status NOT IN ('Cancelled', 'Canceled', 'Completed')
                ];
            }

            return [
                SELECT Id, SchedStartTime, SchedEndTime
                FROM ServiceAppointment
                WHERE (ParentRecordId = :patientAccountId OR AccountId = :patientAccountId)
                  AND SchedStartTime != null
                  AND SchedEndTime != null
                  AND SchedStartTime < :requestedEnd
                  AND SchedEndTime > :requestedStart
                  AND Status NOT IN ('Cancelled', 'Canceled', 'Completed')
                  AND Id != :excludeAppointmentId
            ];
        }

        List<ServiceAppointment> fetchUpcomingAppointments(
            Id accountId,
            Integer limitRows,
            DateTime nowValue
        ) {
            if (accountId == null) {
                return new List<ServiceAppointment>();
            }

            Integer safeLimit = (limitRows != null && limitRows > 0) ? limitRows : 3;

            return [
                SELECT Id,
                       AppointmentNumber,
                       Status,
                       Subject,
                       ParentRecordId,
                       ContactId,
                       Account__c,
                       SchedStartTime,
                       SchedEndTime,
                       ServiceTerritory.Name,
                       Contact.Name,
                       Account__r.Name
                FROM ServiceAppointment
                WHERE (ParentRecordId = :accountId OR AccountId = :accountId)
                  AND SchedStartTime >= :nowValue
                  AND Status NOT IN ('Cancelled', 'Completed')
                ORDER BY SchedStartTime ASC NULLS LAST
                LIMIT :safeLimit
            ];
        }

        List<ServiceAppointment> fetchAppointments(Id accountId, Integer limitRows) {
            if (accountId == null) {
                return new List<ServiceAppointment>();
            }

            Integer safeLimit = (limitRows != null && limitRows > 0) ? limitRows : 50;

            return [
                SELECT Id,
                       AppointmentNumber,
                       Status,
                       Subject,
                       ParentRecordId,
                       ContactId,
                       Account__c,
                       SchedStartTime,
                       SchedEndTime,
                       ServiceTerritory.Name,
                       Contact.Name,
                       Account__r.Name
                FROM ServiceAppointment
                WHERE (ParentRecordId = :accountId OR AccountId = :accountId)
                ORDER BY SchedStartTime DESC NULLS LAST
                LIMIT :safeLimit
            ];
        }

        ServiceAppointment fetchAppointmentForAccount(Id accountId, String appointmentId) {
            List<ServiceAppointment> matches = [
                SELECT Id,
                       Status,
                       SchedStartTime,
                       SchedEndTime,
                       ParentRecordId,
                       ContactId,
                       Contact.AccountId,
                       AccountId,
                       Account__c
                FROM ServiceAppointment
                WHERE Id = :appointmentId
                  AND (ParentRecordId = :accountId OR AccountId = :accountId)
                LIMIT 1
            ];

            return matches.isEmpty() ? null : matches[0];
        }

        ServiceAppointment fetchAppointmentById(String appointmentId) {
            List<ServiceAppointment> matches = [
                SELECT Id,
                       Status,
                       SchedStartTime,
                       SchedEndTime,
                       ParentRecordId,
                       ContactId,
                       Contact.AccountId,
                       AccountId,
                       Account__c
                FROM ServiceAppointment
                WHERE Id = :appointmentId
                LIMIT 1
            ];

            return matches.isEmpty() ? null : matches[0];
        }
    }
}
