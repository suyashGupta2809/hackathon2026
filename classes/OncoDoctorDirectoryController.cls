public with sharing class OncoDoctorDirectoryController {
    public class DoctorRow {
        @AuraEnabled public String contactId;
        @AuraEnabled public String doctorName;
        @AuraEnabled public Decimal rating;
        @AuraEnabled public String ratingLabel;
        @AuraEnabled public List<String> specialties;
        @AuraEnabled public String specialtiesLabel;
        @AuraEnabled public String hospitalAccountId;
        @AuraEnabled public String hospitalName;
    }

    @AuraEnabled(cacheable=true)
    public static List<DoctorRow> getDoctorDirectory() {
        DoctorAccess doctorAccess = new DoctorAccess();
        return buildDoctorRows(doctorAccess.fetchSchedulableDoctors());
    }

    private static List<DoctorRow> buildDoctorRows(List<Contact> providerContacts) {
        List<DoctorRow> rows = new List<DoctorRow>();

        for (Contact providerContact : providerContacts) {
            DoctorRow row = new DoctorRow();
            row.contactId = providerContact.Id;
            row.doctorName = providerContact.Name;
            row.rating = providerContact.Doctor_Rating__c;
            row.ratingLabel =
                providerContact.Doctor_Rating__c == null
                    ? 'Not rated'
                    : String.valueOf(providerContact.Doctor_Rating__c.setScale(1));

            List<String> specialties = splitSpecialties(providerContact.Doctor_Specialties__c);
            row.specialties = specialties;
            row.specialtiesLabel = specialties.isEmpty() ? 'General Oncology' : String.join(specialties, ', ');
            row.hospitalAccountId = providerContact.AccountId;
            row.hospitalName = providerContact.Account != null ? providerContact.Account.Name : 'Hospital unavailable';
            rows.add(row);
        }

        return rows;
    }

    @TestVisible
    private static List<String> splitSpecialties(String rawValue) {
        List<String> specialties = new List<String>();
        if (String.isBlank(rawValue)) {
            return specialties;
        }

        for (String specialtyValue : rawValue.split(';')) {
            String trimmedValue = specialtyValue != null ? specialtyValue.trim() : null;
            if (String.isNotBlank(trimmedValue)) {
                specialties.add(trimmedValue);
            }
        }

        return specialties;
    }

    private without sharing class DoctorAccess {
        List<Contact> fetchSchedulableDoctors() {
            return [
                SELECT Id,
                       Name,
                       AccountId,
                       Account.Name,
                       Account.OperatingHoursId,
                       Doctor_Rating__c,
                       Doctor_Specialties__c
                FROM Contact
                WHERE AccountId != null
                  AND Account.IsPersonAccount = false
                  AND Account.OperatingHoursId != null
                ORDER BY Doctor_Rating__c DESC NULLS LAST, Name ASC
            ];
        }
    }
}