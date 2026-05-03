public without sharing class DoctorsFetchByHospital {

    public class Request {
        @InvocableVariable(required=true)
        public Id hospitalId;
    }

    public class Response {
        @InvocableVariable public List<CareProviderFacilitySpecialty> practitionerRecords;
        /*@InvocableVariable public Id doctorId;
        @InvocableVariable public String doctorName;
        @InvocableVariable public String hospitalName;
        @InvocableVariable public Decimal rating;
        @InvocableVariable public String specialty;*/
    }

    @InvocableMethod(label='Fetch Doctors By Hospital')
    public static List<Response> fetchDoctors(List<Request> requestList){

        Set<Id> hospitalIds = new Set<Id>();

        for(Request req : requestList){
            if(req.hospitalId != null){
                hospitalIds.add(req.hospitalId);
            }
        }

        List<CareProviderFacilitySpecialty> cpfsList = [
            SELECT 
                Name,
                Account.Name,
                PractitionerFacility.PractitionerId,
                PractitionerFacility.Practitioner.Name,
                PractitionerFacility.Practitioner.Doctor_Rating__c
            FROM CareProviderFacilitySpecialty
            WHERE AccountId IN :hospitalIds
        ];
        Response res = new Response();
        res.practitionerRecords = cpfsList;

        /*Map<Id, List<Response>> hospitalMap = new Map<Id, List<Response>>();

        for(CareProviderFacilitySpecialty cpfs : cpfsList){

            Id accId = cpfs.AccountId;

            if(!hospitalMap.containsKey(accId)){
                hospitalMap.put(accId, new List<Response>());
            }

            Response res = new Response();
            res.practitionerRecords = cpfs;
            res.doctorId = cpfs.PractitionerFacility.PractitionerId;
            res.doctorName = cpfs.PractitionerFacility.Practitioner.Name;
            res.hospitalName = cpfs.Account.Name;
            res.rating = cpfs.PractitionerFacility.Practitioner.Doctor_Rating__c;
            res.specialty = cpfs.Name;

            
        }*/
		//hospitalMap.get(accId).add(res);
        List<Response> finalResponse = new List<Response>();
        finalResponse.add(res);
        /*for(Request req : requestList){
            if(hospitalMap.containsKey(req.hospitalId)){
                finalResponse.addAll(hospitalMap.get(req.hospitalId));
            }
        }*/

        return finalResponse;
    }
}