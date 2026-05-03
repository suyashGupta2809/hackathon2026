/**
 * DoctorSearchController.cls
 *
 * Searches CareProviderFacilitySpecialty records by:
 *   - Doctor name  (PractitionerFacility.Name)
 *   - Department   (CareProviderFacilitySpecialty.Name)
 *   - Hospital     (Account.Name)
 *
 * Returns top 5 results ordered by PractitionerFacility.Rating__c DESC.
 */
public with sharing class DoctorSearchController {

    @AuraEnabled(cacheable=true)
    public static List<CareProviderFacilitySpecialty> searchDoctors(String searchTerm) {

        if (String.isBlank(searchTerm)) {
            return new List<CareProviderFacilitySpecialty>();
        }

        String likeTerm = '%' + String.escapeSingleQuotes(searchTerm.trim()) + '%';

        return [
            SELECT
                Id,
                Name,
                Account.Name,
                PractitionerFacility.Name,
                PractitionerFacility.Rating__c
            FROM CareProviderFacilitySpecialty
            WHERE
                PractitionerFacility.Name LIKE :likeTerm
                OR Name                   LIKE :likeTerm
                OR Account.Name           LIKE :likeTerm
            ORDER BY PractitionerFacility.Rating__c DESC NULLS LAST
            LIMIT 5
        ];
    }
}