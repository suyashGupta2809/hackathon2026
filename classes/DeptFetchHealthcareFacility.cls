public without sharing class DeptFetchHealthcareFacility {

    // 🔹 Input Wrapper
    public class Request {
        @InvocableVariable(required=true description='Healthcare Facility Name (Hospital)')
        public String healthcareFacilityName;
    }

    // 🔹 Output Wrapper
    public class Response {
        @InvocableVariable
        public Id specialtyId;

        @InvocableVariable
        public String specialtyName;

        @InvocableVariable
        public String practitionerFacilityName;

        @InvocableVariable
        public String hospitalName;
    }

    // 🔥 Invocable Method
    @InvocableMethod(label='Fetch Specialties By Facility Name'
                     description='Fetch specialties using Healthcare Facility (Hospital) Name')
    public static List<List<Response>> depts(List<Request> requestList){

        // Step 1: Collect hospital names
        Set<String> facilityNames = new Set<String>();

        for(Request req : requestList){
            if(String.isNotBlank(req.healthcareFacilityName)){
                facilityNames.add(req.healthcareFacilityName);
            }
        }

        // Step 2: Get Account (Hospital)
        Map<String, Id> facilityToAccountId = new Map<String, Id>();

        for(Account acc : [
            SELECT Id, Name
            FROM Account
            WHERE Name IN :facilityNames
        ]){
            facilityToAccountId.put(acc.Name, acc.Id);
        }

        // Step 3: Get CareProviderFacilitySpecialty
        Map<Id, List<Response>> accIdToSpecialties = new Map<Id, List<Response>>();

        for(CareProviderFacilitySpecialty cpfs : [
            SELECT Id, Name, AccountId, Account.Name, PractitionerFacility.Name
            FROM CareProviderFacilitySpecialty
            WHERE AccountId IN :facilityToAccountId.values()
        ]){
            if(!accIdToSpecialties.containsKey(cpfs.AccountId)){
                accIdToSpecialties.put(cpfs.AccountId, new List<Response>());
            }

            Response res = new Response();
            res.specialtyId = cpfs.Id;
            res.specialtyName = cpfs.Name;
            res.hospitalName = cpfs.Account.Name;

            accIdToSpecialties.get(cpfs.AccountId).add(res);
        }

        // Step 4: Prepare final response (maintain order)
        List<List<Response>> finalResponse = new List<List<Response>>();

        for(Request req : requestList){
            if(facilityToAccountId.containsKey(req.healthcareFacilityName)){
                Id accId = facilityToAccountId.get(req.healthcareFacilityName);

                if(accIdToSpecialties.containsKey(accId)){
                    finalResponse.add(accIdToSpecialties.get(accId));
                } else {
                    finalResponse.add(new List<Response>());
                }
            } else {
                finalResponse.add(new List<Response>());
            }
        }

        return finalResponse;
    }
}