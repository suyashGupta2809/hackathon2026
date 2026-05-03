public with sharing class ServiceAppointmentNotificationService {

    private static Boolean isRunning = false;
    private static final Set<String> CANCELED_STATUSES = new Set<String>{ 'Canceled', 'Cancelled' };

    public static void handleAfterUpdate(List<ServiceAppointment> newList, Map<Id, ServiceAppointment> oldMap) {

        System.debug('🔥 START');

        if (isRunning || newList == null || oldMap == null) {
            return;
        }

        isRunning = true;

        try {

            Map<Id, ServiceAppointment> toNotify = new Map<Id, ServiceAppointment>();
            Map<Id, String> reasonMap = new Map<Id, String>();

            // 🔍 Detect changes
            for (ServiceAppointment sa : newList) {

                ServiceAppointment oldSa = oldMap.get(sa.Id);
                if (oldSa == null) continue;

                Boolean isCanceled = CANCELED_STATUSES.contains(sa.Status) &&
                                     !CANCELED_STATUSES.contains(oldSa.Status);

                Boolean isRescheduled = sa.SchedStartTime != oldSa.SchedStartTime;

                if (isCanceled) {
                    toNotify.put(sa.Id, sa);
                    reasonMap.put(sa.Id, 'Canceled');
                }
                else if (isRescheduled) {
                    toNotify.put(sa.Id, sa);
                    reasonMap.put(sa.Id, 'Rescheduled');
                }
            }

            if (toNotify.isEmpty()) return;

            // 🔹 Collect Ids
            Set<Id> contactIds = new Set<Id>();
            Set<Id> hospitalAccountIds = new Set<Id>();
            Set<Id> parentAccountIds = new Set<Id>();

            for (ServiceAppointment sa : toNotify.values()) {

                // Doctor
                if (sa.ContactId != null) {
                    contactIds.add(sa.ContactId);
                }

                // 🏥 Hospital (IMPORTANT)
                Id hospitalId = sa.Account__c != null ? sa.Account__c : sa.AccountId;
                if (hospitalId != null) {
                    hospitalAccountIds.add(hospitalId);
                }

                // 👤 Patient (Parent Account)
                if (sa.ParentRecordId != null) {
                    parentAccountIds.add(sa.ParentRecordId);
                }
            }

            // 🔹 Doctor Map
            Map<Id, Contact> contactMap = new Map<Id, Contact>();
            if (!contactIds.isEmpty()) {
                contactMap = new Map<Id, Contact>([
                    SELECT Id, Name
                    FROM Contact
                    WHERE Id IN :contactIds
                ]);
            }

            // 🔹 Hospital Map
            Map<Id, Account> hospitalMap = new Map<Id, Account>();
            if (!hospitalAccountIds.isEmpty()) {
                hospitalMap = new Map<Id, Account>([
                    SELECT Id, Name
                    FROM Account
                    WHERE Id IN :hospitalAccountIds
                ]);
            }

            // 🔹 Parent Account Map (Patient)
            Map<Id, Account> parentAccountMap = new Map<Id, Account>();
            if (!parentAccountIds.isEmpty()) {
                parentAccountMap = new Map<Id, Account>([
                    SELECT Id, Name, PersonEmail, IsPersonAccount
                    FROM Account
                    WHERE Id IN :parentAccountIds
                ]);
            }

            List<Messaging.SingleEmailMessage> emailList = new List<Messaging.SingleEmailMessage>();

            // 📩 Prepare Emails
            for (ServiceAppointment sa : toNotify.values()) {

                String recipientEmail = getRecipientEmail(sa, parentAccountMap);

                System.debug('📧 Email: ' + recipientEmail);

                if (String.isBlank(recipientEmail)) continue;

                // 👨‍⚕️ Doctor
                String doctorName = contactMap.containsKey(sa.ContactId)
                    ? contactMap.get(sa.ContactId).Name
                    : 'Doctor';

                // 🏥 Hospital Name (FINAL FIX)
                Id hospitalId = sa.Account__c != null ? sa.Account__c : sa.AccountId;
                String hospitalName = hospitalMap.containsKey(hospitalId)
                    ? hospitalMap.get(hospitalId).Name
                    : 'Hospital';

                System.debug('🏥 Hospital: ' + hospitalName);

                String subject;
                String body;

                if (reasonMap.get(sa.Id) == 'Canceled') {

                    subject = 'Appointment Canceled';

                    body = EmailTemplateBuilder.buildCancelEmail(
                        doctorName,
                        hospitalName,
                        sa.SchedStartTime
                    );
                }
                else {

                    subject = 'Appointment Rescheduled';

                    body = EmailTemplateBuilder.buildRescheduleEmail(
                        doctorName,
                        hospitalName,
                        oldMap.get(sa.Id).SchedStartTime,
                        sa.SchedStartTime
                    );
                }

                Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
                mail.setToAddresses(new List<String>{ recipientEmail });
                mail.setSubject(subject);
                mail.setHtmlBody(body);

                emailList.add(mail);
            }

            // ⚠️ Limit handling
            if (emailList.size() > 10) {
                List<Messaging.SingleEmailMessage> limitedList = new List<Messaging.SingleEmailMessage>();
                for (Integer i = 0; i < 10; i++) {
                    limitedList.add(emailList[i]);
                }
                emailList = limitedList;
            }

            if (!emailList.isEmpty()) {
                Messaging.sendEmail(emailList);
            }

        } finally {
            isRunning = false;
        }
    }

    // 📧 EMAIL FROM PARENT ACCOUNT
    private static String getRecipientEmail(ServiceAppointment sa, Map<Id, Account> parentAccountMap) {

        if (sa.ParentRecordId == null) return null;

        Account acc = parentAccountMap.get(sa.ParentRecordId);

        if (acc == null) return null;

        if (acc.IsPersonAccount && !String.isBlank(acc.PersonEmail)) {
            return acc.PersonEmail;
        }

        return null;
    }
}