public without sharing class DoctorsFetchUsingDepartments {

    // 🔹 Input Wrapper
    public class Request {
        @InvocableVariable(required=true description='Department / Specialty Name')
        public String departmentName;
    }

    // 🔹 Output Wrapper
    public class Response {
        @InvocableVariable public Id doctorId;           // This should be Contact Id (003...)
        @InvocableVariable public String doctorName;
        @InvocableVariable public String departmentName;
        @InvocableVariable public String hospitalName;
    }

    // 🔥 Invocable Method
    @InvocableMethod(label='Fetch Doctors By Department Name'
                     description='Fetch doctors using Department (Specialty) Name')
    public static List<List<Response>> docs(List<Request> requestList){
        
        if (requestList == null || requestList.isEmpty()) {
            return new List<List<Response>>();
        }

        // Step 1: Collect department names
        Set<String> deptNames = new Set<String>();
        for(Request req : requestList){
            if(String.isNotBlank(req.departmentName)){
                deptNames.add(req.departmentName);
            }
        }

        // Step 2: Query with proper relationship to get Practitioner (Contact)
        List<CareProviderFacilitySpecialty> cpfsList = [
            SELECT 
                Id,
                Name,
                Account.Name,
                PractitionerFacility.PractitionerId,           // This is the Contact Id (003...)
                PractitionerFacility.Practitioner.Name         // Doctor's Name
            FROM CareProviderFacilitySpecialty
            WHERE Name IN :deptNames
              AND PractitionerFacility.PractitionerId != null
        ];

        // Step 3: Build map Department → List of Doctors
        Map<String, List<Response>> deptDoctorMap = new Map<String, List<Response>>();

        for(CareProviderFacilitySpecialty cpfs : cpfsList){
            String deptName = cpfs.Name;

            if(!deptDoctorMap.containsKey(deptName)){
                deptDoctorMap.put(deptName, new List<Response>());
            }

            Response res = new Response();
            res.doctorId       = cpfs.PractitionerFacility.PractitionerId;     // ← Correct Doctor Contact Id
            res.doctorName     = cpfs.PractitionerFacility.Practitioner.Name; // ← Doctor Name
            res.departmentName = deptName;
            res.hospitalName   = cpfs.Account.Name;

            deptDoctorMap.get(deptName).add(res);
        }

        // Step 4: Return response maintaining input order
        List<List<Response>> finalResponse = new List<List<Response>>();
        for(Request req : requestList){
            if(deptDoctorMap.containsKey(req.departmentName)){
                finalResponse.add(deptDoctorMap.get(req.departmentName));
            } else {
                finalResponse.add(new List<Response>()); // empty list if no doctors found
            }
        }

        return finalResponse;
    }
}