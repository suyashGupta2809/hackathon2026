global with sharing class DoctorAppointmentService {

    @JsonAccess(serializable='always' deserializable='always')
    global class AppointmentRequest {

        @InvocableVariable
        global SlotRequest slotFilter; // ← top-level class
    }

    @JsonAccess(serializable='always' deserializable='always')
    global class AppointmentResponse {
        @InvocableVariable
        global SlotResponse appointmentResult; // ← top-level class
    }

    @InvocableMethod(
        label='Find Available Appointment Slots'
        description='Shows custom UI to collect date and slot from user.'
    )
    global static List<AppointmentResponse> findAvailableSlots(
        List<AppointmentRequest> requests
    ) {
        if (requests == null || requests.isEmpty()) {
            return new List<AppointmentResponse>();
        }

        AppointmentRequest req = requests[0];
        SlotRequest slotReq = req.slotFilter != null ? req.slotFilter : new SlotRequest();

        System.debug('AppointmentRequest: ' + JSON.serialize(req));

        SlotResponse response = new SlotResponse();
        response.practitionerId = slotReq.practitionerId;
        response.patientId      = getPatientIdFromLoggedInUser();
        response.selectedDate   = slotReq.selectedDate;
        response.selectedSlot   = slotReq.selectedSlot;
        response.slotConfirmed  = (
            slotReq.selectedSlot != null &&
            slotReq.selectedSlot != ''
        );

        AppointmentResponse result = new AppointmentResponse();
        result.appointmentResult = response;

        System.debug('Result: ' + JSON.serialize(result));
        return new List<AppointmentResponse>{ result };
    }

    private static String getPatientIdFromLoggedInUser() {
        return '005bm00000O7y6TAAR';
    }
}