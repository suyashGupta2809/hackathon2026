public without sharing class DoctorsFetchByCityAndCancer {

    public class Request {
        @InvocableVariable(required=true)
        public String city;

        @InvocableVariable(required=true)
        public String cancerType;
    }

    public class Response {
        @InvocableVariable public Id doctorId;
        @InvocableVariable public String doctorName;
        @InvocableVariable public String hospitalName;
        @InvocableVariable public Decimal rating;
        @InvocableVariable public String specialty;
    }

    @InvocableMethod(label='Fetch Doctors By City And Cancer Type')
    public static List<List<Response>> fetchDoctors(List<Request> requestList){

        Set<String> cities = new Set<String>();
        Set<String> cancerTypes = new Set<String>();

        for(Request req : requestList){
            if(String.isNotBlank(req.city)){
                cities.add(req.city);
            }
            if(String.isNotBlank(req.cancerType)){
                cancerTypes.add(req.cancerType);
            }
        }

        // Step 1: Get Operating Hours from City
        Map<String, Id> cityToOH = new Map<String, Id>();

        for(ServiceTerritory st : [
            SELECT Name, OperatingHoursId
            FROM ServiceTerritory
            WHERE Name IN :cities
        ]){
            cityToOH.put(st.Name, st.OperatingHoursId);
        }

        Set<Id> ohIds = new Set<Id>(cityToOH.values());

        // Step 2: Get Facilities
        Map<Id, Set<Id>> ohToFacilityIds = new Map<Id, Set<Id>>();

        for(HealthcarePractitionerFacility hpf : [
            SELECT OperatingHoursId, AccountId
            FROM HealthcarePractitionerFacility
            WHERE OperatingHoursId IN :ohIds
        ]){
            if(!ohToFacilityIds.containsKey(hpf.OperatingHoursId)){
                ohToFacilityIds.put(hpf.OperatingHoursId, new Set<Id>());
            }
            ohToFacilityIds.get(hpf.OperatingHoursId).add(hpf.AccountId);
        }

        Set<Id> allFacilityIds = new Set<Id>();
        for(Set<Id> ids : ohToFacilityIds.values()){
            allFacilityIds.addAll(ids);
        }

        // Step 3: Fetch Doctors (ONLY FIX HERE)
        List<CareProviderFacilitySpecialty> cpfsList = [
            SELECT 
                Name,
                Account.Name,
                AccountId,
                PractitionerFacility.PractitionerId,
                PractitionerFacility.Practitioner.Name,
                PractitionerFacility.Practitioner.Doctor_Rating__c
            FROM CareProviderFacilitySpecialty
            WHERE AccountId IN :allFacilityIds
              AND Name IN :cancerTypes
        ];

        List<Response> tempList = new List<Response>();

        for(CareProviderFacilitySpecialty cpfs : cpfsList){

            Response res = new Response();
            res.doctorId = cpfs.PractitionerFacility.PractitionerId;
            res.doctorName = cpfs.PractitionerFacility.Practitioner.Name;
            res.hospitalName = cpfs.Account.Name;
            res.rating = cpfs.PractitionerFacility.Practitioner.Doctor_Rating__c;
            res.specialty = cpfs.Name;

            tempList.add(res);
        }

        // Same response for each request (Agentforce style)
        List<List<Response>> finalResponse = new List<List<Response>>();

        for(Request req : requestList){
            finalResponse.add(tempList);
        }

        return finalResponse;
    }
}