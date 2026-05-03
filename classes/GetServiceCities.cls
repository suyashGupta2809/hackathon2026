public with sharing class GetServiceCities {
    
    @InvocableMethod(
        label='Fetch Serviceable Cities' 
        description='Fetches all active service cities (Service Territories) available for appointment booking. Used by the agent to display city options to the user.'
    )
    public static List<List<CityResponse>> getCities(List<CityRequest> requests) {
        
        List<CityResponse> responseList = new List<CityResponse>();
        
        try {
            // Query active Service Territories (Cities)
            List<ServiceTerritory> territories = [
                SELECT Name, Id 
                FROM ServiceTerritory 
                WHERE IsActive = true
                ORDER BY Name
            ];
            CityResponse res = new CityResponse();
            res.cities = territories;
            responseList.add(res);
            
        } catch (Exception e) {
            CityResponse res = new CityResponse();
            res.cities = new List<ServiceTerritory>();
            res.errorMessage = 'Error fetching service cities: ' + e.getMessage();
            responseList.add(res);
        }
        
        return new List<List<CityResponse>>{responseList};
    }
    
    // 🔹 Request Wrapper (empty but required for Invocable)
    public class CityRequest {
        @InvocableVariable(description='Input placeholder. No data required to fetch service cities.')
        public String dummy;
    }
    
    // 🔹 Response Wrapper
    public class CityResponse {
        
        @InvocableVariable(
            description='List of available service cities (Service Territory names) that can be shown to the user for selection.'
        )
        public List<ServiceTerritory> cities;
        
        @InvocableVariable(
            description='Error message in case fetching cities fails. Empty if successful.'
        )
        public String errorMessage;
    }
}