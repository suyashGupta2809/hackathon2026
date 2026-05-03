public class ServiceAppointmentTH {

    public static void validateAppointments(List<ServiceAppointment> newAppointments) {

        Set<Id> doctorIds = new Set<Id>();

        // Collect Doctor (Contact) Ids
        for(ServiceAppointment sa : newAppointments){
            if(sa.ContactId != null){
                doctorIds.add(sa.ContactId);
            }
        }

        if(doctorIds.isEmpty()) return;

        // Fetch existing appointments for same doctors
        List<ServiceAppointment> existingAppointments = [
            SELECT Id, ContactId, EarliestStartTime, DueDate,SchedStartTime,SchedEndTime
            FROM ServiceAppointment
            WHERE ContactId IN :doctorIds
        ];

        // Validate overlap
        for(ServiceAppointment newSA : newAppointments){

            if(newSA.ContactId == null || newSA.SchedStartTime == null || newSA.SchedEndTime == null){
                continue;
            }

            for(ServiceAppointment oldSA : existingAppointments){

                // Skip same record in update
                if(newSA.Id != null && newSA.Id == oldSA.Id){
                    continue;
                }

                if(newSA.ContactId == oldSA.ContactId){

                    Datetime newStart = newSA.SchedStartTime;
                    Datetime newEnd   = newSA.SchedEndTime;

                    Datetime oldStart = oldSA.SchedStartTime;
                    Datetime oldEnd   = oldSA.SchedEndTime;

                    // 🔥 OVERLAP CONDITION
                    if(newStart < oldEnd && newEnd > oldStart){
                        newSA.addError('This doctor already has an appointment during this time. Please choose a different slot.');
                    }
                }
            }
        }
    }
}