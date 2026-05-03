/**
 * OncoHomeController
 *
 * Apex methods used by the Onco Global Home page LWC components.
 */
public with sharing class OncoHomeController {

    public class PatientIdentityResult {
        @AuraEnabled public String accountId;
        @AuraEnabled public String contactId;
        @AuraEnabled public String email;
    }

    private class PatientIdentity {
        public String accountId;
        public String contactId;
        public String email;
    }

    @AuraEnabled(cacheable=true)
    public static PatientIdentityResult getPatientIdentity() {
        PatientIdentity identity = resolveLoggedInPatientIdentity();

        PatientIdentityResult result = new PatientIdentityResult();
        result.accountId = identity.accountId;
        result.contactId = identity.contactId;
        result.email = identity.email;
        return result;
    }

    /**
     * Returns lightweight patient context for the shell:
     * name, initials, notification counts, next appointment label.
     */
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getPatientContext(String accountId) {
        try {
            PatientIdentity identity = resolveLoggedInPatientIdentity();
            String effectiveAccountId = resolveEffectiveAccountId(
                accountId,
                identity != null ? identity.accountId : null
            );

            if (String.isBlank(effectiveAccountId)) {
                return buildEmptyPatientContext();
            }

            DateTime nowValue = DateTime.now();

            List<Account> patients = [
                SELECT Id, FirstName, LastName, Name
                FROM Account
                WHERE Id = :effectiveAccountId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];

            if (patients.isEmpty()) {
                return buildEmptyPatientContext();
            }

            Account patient = patients[0];

            Id patientAccountId = patient.Id;
            AppointmentAccess appointmentAccess = new AppointmentAccess();

            Integer upcomingAppts =
                appointmentAccess.countUpcomingAppointments(patientAccountId, nowValue);

            Integer unreadMsgs = getActiveMessagingSessionCount(patient.Id, identity.contactId);

            String nextLabel = '';
            List<ServiceAppointment> nextAppts =
                appointmentAccess.fetchUpcomingAppointments(patientAccountId, nowValue, 1);

            if (!nextAppts.isEmpty()) {
                Long diffMs = nextAppts[0].SchedStartTime.getTime() - nowValue.getTime();
                Long diffDays = diffMs / (1000 * 60 * 60 * 24);
                if (diffDays == 0) {
                    nextLabel = 'Appointment today';
                } else if (diffDays == 1) {
                    nextLabel = 'Appointment tomorrow';
                } else {
                    nextLabel = 'Next appointment in ' + diffDays + ' days';
                }
            }

            String initials = '';
            if (String.isNotBlank(patient.FirstName)) {
                initials += patient.FirstName.substring(0, 1);
            }
            if (String.isNotBlank(patient.LastName)) {
                initials += patient.LastName.substring(0, 1);
            }

            return new Map<String, Object>{
                'fullName' => patient.Name,
                'firstName' => patient.FirstName,
                'initials' => initials.toUpperCase(),
                'upcomingAppointments' => upcomingAppts,
                'unreadMessages' => unreadMsgs,
                'hasNotifications' => (upcomingAppts > 0 || unreadMsgs > 0),
                'nextAppointmentLabel' => nextLabel
            };
        } catch (Exception e) {
            throw new AuraHandledException(
                'Could not load patient context: ' + e.getMessage()
            );
        }
    }

    /**
     * Returns all stat card values in a single Apex call.
     */
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getPatientStats(String accountId) {
        try {
            PatientIdentity identity = resolveLoggedInPatientIdentity();
            String effectiveAccountId = resolveEffectiveAccountId(
                accountId,
                identity != null ? identity.accountId : null
            );

            if (String.isBlank(effectiveAccountId)) {
                return buildEmptyPatientStats();
            }

            DateTime nowValue = DateTime.now();

            Id effectivePatientAccountId = (Id) effectiveAccountId;
            AppointmentAccess appointmentAccess = new AppointmentAccess();
            List<ServiceAppointment> upcomingAppts =
                appointmentAccess.fetchUpcomingAppointments(
                    effectivePatientAccountId,
                    nowValue,
                    50
                );

            Integer upcomingCount = upcomingAppts.size();
            String nextLabel = 'No upcoming';
            Boolean trendUp = false;

            if (!upcomingAppts.isEmpty()) {
                Long diffMs = upcomingAppts[0].SchedStartTime.getTime() - nowValue.getTime();
                Long diffDays = diffMs / (1000 * 60 * 60 * 24);
                if (diffDays == 0) {
                    nextLabel = 'Today';
                } else if (diffDays == 1) {
                    nextLabel = 'Tomorrow';
                } else {
                    nextLabel = 'In ' + diffDays + ' days';
                }
                trendUp = upcomingCount > 1;
            }

            Integer teamMemberCount = 0;
            String leadDoctor = '';
            Map<String, Schema.SObjectType> globalDescribe = Schema.getGlobalDescribe();

            if (globalDescribe.containsKey('CareTeamMember')) {
                Map<String, Schema.SObjectField> careTeamFields =
                    globalDescribe.get('CareTeamMember').getDescribe().fields.getMap();

                if (
                    careTeamFields.containsKey('Patient__c') &&
                    careTeamFields.containsKey('Status__c') &&
                    careTeamFields.containsKey('Role__c')
                ) {
                    String careTeamQuery =
                        'SELECT Id, Role__c' +
                        (careTeamFields.containsKey('Member__c') ? ', Member__r.Name' : '') +
                        ' FROM CareTeamMember' +
                        ' WHERE Patient__c = :effectiveAccountId' +
                        ' AND Status__c = \'Active\'' +
                        ' ORDER BY Role__c ASC';

                    List<SObject> teamMembers = Database.query(careTeamQuery);
                    teamMemberCount = teamMembers.size();

                    for (SObject memberRecord : teamMembers) {
                        String role = (String) memberRecord.get('Role__c');
                        if (role == 'Lead Oncologist' || role == 'Primary') {
                            SObject memberLookup = memberRecord.getSObject('Member__r');
                            if (memberLookup != null) {
                                leadDoctor = (String) memberLookup.get('Name');
                            }
                            break;
                        }
                    }
                }
            }

            Integer planCount = 0;
            Integer reviewDuePlanCount = 0;

            if (globalDescribe.containsKey('CarePlan')) {
                Map<String, Schema.SObjectField> carePlanFields =
                    globalDescribe.get('CarePlan').getDescribe().fields.getMap();

                if (carePlanFields.containsKey('SubjectId') && carePlanFields.containsKey('Status')) {
                    planCount = Database.countQuery(
                        'SELECT COUNT() FROM CarePlan' +
                        ' WHERE SubjectId = :effectiveAccountId' +
                        ' AND Status = \'Active\''
                    );

                    if (carePlanFields.containsKey('Review_Date__c')) {
                        reviewDuePlanCount = Database.countQuery(
                            'SELECT COUNT() FROM CarePlan' +
                            ' WHERE SubjectId = :effectiveAccountId' +
                            ' AND Status = \'Active\'' +
                            ' AND Review_Date__c <= :Date.today()'
                        );
                    }
                }
            }

            Boolean reviewDue = reviewDuePlanCount > 0;
            String progressLabel =
                planCount > 0
                    ? planCount + ' plan' + (planCount > 1 ? 's' : '') + ' active'
                    : '';

            Integer unreadCount = getActiveMessagingSessionCount(effectiveAccountId, identity.contactId);
            Integer urgentCount = [
                SELECT COUNT()
                FROM Case
                WHERE AccountId = :effectiveAccountId
                AND Status = 'New'
                AND Priority = 'High'
            ];

            return new Map<String, Object>{
                'upcomingAppointments' => upcomingCount,
                'nextAppointmentLabel' => nextLabel,
                'appointmentTrendUp' => trendUp,
                'careTeamMembers' => teamMemberCount,
                'leadDoctorName' => leadDoctor,
                'activeCarePlans' => planCount,
                'hasCarePlanReviewDue' => reviewDue,
                'carePlanProgressLabel' => progressLabel,
                'unreadMessages' => unreadCount,
                'urgentMessages' => urgentCount
            };
        } catch (Exception e) {
            throw new AuraHandledException(
                'Could not load patient stats: ' + e.getMessage()
            );
        }
    }

    private static Integer getActiveMessagingSessionCount(String accountId, String contactId) {
        Map<String, Schema.SObjectType> globalDescribe = Schema.getGlobalDescribe();
        if (!globalDescribe.containsKey('MessagingSession')) {
            return 0;
        }

        Map<String, Schema.SObjectField> fields =
            globalDescribe.get('MessagingSession').getDescribe().fields.getMap();

        String filterField;
        String filterValue;

        if (!String.isBlank(accountId) && fields.containsKey('AccountId')) {
            filterField = 'AccountId';
            filterValue = accountId;
        } else if (!String.isBlank(contactId) && fields.containsKey('ContactId')) {
            filterField = 'ContactId';
            filterValue = contactId;
        } else if (!String.isBlank(contactId) && fields.containsKey('EndUserContactId')) {
            filterField = 'EndUserContactId';
            filterValue = contactId;
        } else if (!String.isBlank(accountId) && fields.containsKey('EndUserAccountId')) {
            filterField = 'EndUserAccountId';
            filterValue = accountId;
        } else {
            return 0;
        }

        String escapedValue = String.escapeSingleQuotes(filterValue);
        String query =
            'SELECT COUNT() FROM MessagingSession ' +
            'WHERE ' + filterField + ' = \'' + escapedValue + '\' ' +
            'AND Status = \'Active\'';

        return Database.countQuery(query);
    }

    @TestVisible
    private static String resolveEffectiveAccountId(String requestedAccountId, String identityAccountId) {
        if (String.isNotBlank(identityAccountId)) {
            return identityAccountId;
        }

        return coerceAccountId(requestedAccountId);
    }

    private static String coerceAccountId(String recordId) {
        if (String.isBlank(recordId)) {
            return null;
        }

        String keyPrefix = recordId.length() >= 3 ? recordId.substring(0, 3) : '';
        if (keyPrefix == '001') {
            return recordId;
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

        return recordId;
    }

    private static PatientIdentity resolveLoggedInPatientIdentity() {
        PatientIdentity identity = new PatientIdentity();

        User userRecord = [
            SELECT AccountId, ContactId, Email, Contact.AccountId
            FROM User
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

        identity.email = userRecord.Email;
        identity.accountId = userRecord.AccountId;
        identity.contactId = userRecord.ContactId;

        if (String.isBlank(identity.accountId) && userRecord.ContactId != null) {
            identity.accountId = userRecord.Contact.AccountId;
        }

        if (String.isBlank(identity.accountId) || String.isBlank(identity.contactId)) {
            hydrateIdentityFromEmail(identity);
        }

        return identity;
    }

    private static void hydrateIdentityFromEmail(PatientIdentity identity) {
        if (identity == null || String.isBlank(identity.email)) {
            return;
        }

        List<Contact> matchingContacts = [
            SELECT Id, AccountId
            FROM Contact
            WHERE Email = :identity.email
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];

        if (!matchingContacts.isEmpty()) {
            if (String.isBlank(identity.contactId)) {
                identity.contactId = matchingContacts[0].Id;
            }
            if (String.isBlank(identity.accountId)) {
                identity.accountId = matchingContacts[0].AccountId;
            }
        }
    }

    private static Map<String, Object> buildEmptyPatientContext() {
        return new Map<String, Object>{
            'fullName' => '',
            'firstName' => '',
            'initials' => '--',
            'upcomingAppointments' => 0,
            'unreadMessages' => 0,
            'hasNotifications' => false,
            'nextAppointmentLabel' => 'No upcoming appointments'
        };
    }

    private static Map<String, Object> buildEmptyPatientStats() {
        return new Map<String, Object>{
            'upcomingAppointments' => 0,
            'nextAppointmentLabel' => 'No upcoming',
            'appointmentTrendUp' => false,
            'careTeamMembers' => 0,
            'leadDoctorName' => '',
            'activeCarePlans' => 0,
            'hasCarePlanReviewDue' => false,
            'carePlanProgressLabel' => '',
            'unreadMessages' => 0,
            'urgentMessages' => 0
        };
    }

    private without sharing class AppointmentAccess {
        Integer countUpcomingAppointments(Id accountId, DateTime nowValue) {
            if (accountId == null) {
                return 0;
            }

            return [
                SELECT COUNT()
                FROM ServiceAppointment
                WHERE (ParentRecordId = :accountId OR AccountId = :accountId)
                AND Status NOT IN ('Canceled', 'Cancelled', 'Completed')
                AND SchedStartTime >= :nowValue
            ];
        }

        List<ServiceAppointment> fetchUpcomingAppointments(
            Id accountId,
            DateTime nowValue,
            Integer limitRows
        ) {
            if (accountId == null) {
                return new List<ServiceAppointment>();
            }

            Integer safeLimit = (limitRows != null && limitRows > 0) ? limitRows : 1;

            return [
                SELECT Id, SchedStartTime, Status
                FROM ServiceAppointment
                WHERE (ParentRecordId = :accountId OR AccountId = :accountId)
                AND Status NOT IN ('Canceled', 'Cancelled', 'Completed')
                AND SchedStartTime >= :nowValue
                ORDER BY SchedStartTime ASC
                LIMIT :safeLimit
            ];
        }
    }
}
