public without sharing class HealthcareFacilityService {

    public class Request {
        @InvocableVariable(required=true 
            description='This variable is used to get city for find HealthcareFacilityService')
        public String city;
    }

    public class Response {
        @InvocableVariable
        public String facilityId;

        @InvocableVariable
        public String facilityName;

        @InvocableVariable
        public String userId;

        @InvocableVariable
        public String contactId;        // ContactId of community user

        @InvocableVariable
        public String patientAccountId; // AccountId of community user ← patient
    }

    @InvocableMethod(label='Get Healthcare Facilities By City'
                     description='Returns list of healthcare facilities based on city')
    public static List<Response> getFacilityNames(List<Request> requestList) {

        // ── Fetch current user ────────────────────────────────────────────────
        String currentUserId       = UserInfo.getUserId();
        String currentAccountId  = null;

        try {
            User u = [
                SELECT Id, ContactId, AccountId
                FROM User
                WHERE Id = :currentUserId
                LIMIT 1
            ];
            currentAccountId = u.AccountId; 
        } catch (Exception e) {
            System.debug('Error fetching user: ' + e.getMessage());
        }

        System.debug('Current User ID    : ' + currentUserId);
        System.debug('Current Account ID : ' + currentAccountId);

        // Step 1: Collect cities
        Set<String> territoryNames = new Set<String>();
        for (Request req : requestList) {
            if (String.isNotBlank(req.city)) {
                territoryNames.add(req.city);
            }
        }

        // Step 2: Get ServiceTerritory → OperatingHoursId
        Map<String, Id> territoryToOH = new Map<String, Id>();
        for (ServiceTerritory st : [
            SELECT Id, Name, OperatingHoursId
            FROM ServiceTerritory
            WHERE Name IN :territoryNames
        ]) {
            territoryToOH.put(st.Name, st.OperatingHoursId);
        }

        // Step 3: Collect OperatingHoursIds
        Set<Id> operatingHourIds = new Set<Id>(territoryToOH.values());

        // Step 4: Query HealthcarePractitionerFacility
        Map<Id, List<Response>> ohToFacilities = new Map<Id, List<Response>>();

        for (HealthcarePractitionerFacility hpf : [
            SELECT Id,
                   OperatingHoursId,
                   AccountId,
                   Account.Name
            FROM HealthcarePractitionerFacility
            WHERE OperatingHoursId IN :operatingHourIds
        ]) {
            if (!ohToFacilities.containsKey(hpf.OperatingHoursId)) {
                ohToFacilities.put(hpf.OperatingHoursId, new List<Response>());
            }

            Response resp          = new Response();
            resp.facilityId        = hpf.AccountId;
            resp.facilityName      = hpf.Account.Name;
            resp.userId            = currentUserId;    // ← assigned
            resp.patientAccountId  = currentAccountId; // ← assigned

            ohToFacilities.get(hpf.OperatingHoursId).add(resp);
        }

        // Step 5: Prepare final response
        List<Response> finalResponse = new List<Response>();

        for (Request req : requestList) {
            if (territoryToOH.containsKey(req.city)) {
                Id ohId = territoryToOH.get(req.city);
                if (ohToFacilities.containsKey(ohId)) {
                    finalResponse.addAll(ohToFacilities.get(ohId));
                }
            }
        }

        return finalResponse;
    }
}