public with sharing class AppointmentSchedulerController {
    
    @AuraEnabled
    public static List<SlotWrapper> getAvailableSlots(Id accountId, Id practitionerId, Date selectedDate) {
        
        if (practitionerId == null || selectedDate == null) {
            return new List<SlotWrapper>();
        }
        
        // 1. Get Operating Hours
        List<HealthcarePractitionerFacility> hpfList = [
            SELECT OperatingHoursId 
            FROM HealthcarePractitionerFacility 
            WHERE PractitionerId = :practitionerId 
            AND AccountId = :accountId 
            AND OperatingHoursId != null
            LIMIT 1
        ];
        
        if (hpfList.isEmpty()) {
            System.debug('ERROR: No HealthcarePractitionerFacility record found');
            return new List<SlotWrapper>();
        }
        
        Id operatingHoursId = hpfList[0].OperatingHoursId;
        
        // 2. Day of Week
        String dayOfWeek = DateTime.newInstance(selectedDate, Time.newInstance(0,0,0,0)).format('EEEE');
        
        // 3. Get Time Slots for the day
        List<TimeSlot> timeSlots = [
            SELECT StartTime, EndTime 
            FROM TimeSlot 
            WHERE OperatingHoursId = :operatingHoursId 
            AND DayOfWeek = :dayOfWeek 
            ORDER BY StartTime
        ];
        
        if (timeSlots.isEmpty()) {
            System.debug('ERROR: No TimeSlot records found for ' + dayOfWeek);
            return new List<SlotWrapper>();
        }
        
        // 4. Get Existing Bookings - Use ContactId (most common when passing Contact ID)
        DateTime startOfDay = DateTime.newInstanceGmt(selectedDate, Time.newInstance(0, 0, 0, 0));
        DateTime endOfDay   = DateTime.newInstanceGmt(selectedDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        
        List<ServiceAppointment> appointments = [
            SELECT SchedStartTime, SchedEndTime 
            FROM ServiceAppointment 
            WHERE ContactId = :practitionerId                    // ← Changed to ContactId
            AND SchedStartTime >= :startOfDay 
            AND SchedStartTime < :endOfDay
            // AND Status NOT IN ('Canceled', 'No Show')         // Uncomment if needed
        ];
        
        System.debug('Appointments found: ' + appointments.size());
        
        // Build booked map
        Map<String, Integer> bookedCountMap = new Map<String, Integer>();
        for (ServiceAppointment sa : appointments) {
            if (sa.SchedStartTime != null && sa.SchedEndTime != null) {
                String key = sa.SchedStartTime.format('HH:mm') + '-' + sa.SchedEndTime.format('HH:mm');
                bookedCountMap.put(key, bookedCountMap.get(key) != null ? bookedCountMap.get(key) + 1 : 1);
            }
        }
        System.debug('bookedCountMap => ' + JSON.serialize(bookedCountMap));
        
        // 5. Generate 30-min slots
        List<SlotWrapper> result = new List<SlotWrapper>();
        for (TimeSlot ts : timeSlots) {
            Map<String, Boolean> slotMap = generate30MinSlots(ts.StartTime, ts.EndTime, bookedCountMap);
            result.add(new SlotWrapper(slotMap));
        }
        
        System.debug('Final SlotWrappers returned: ' + result.size());
        return result;
    }
    
    private static Map<String, Boolean> generate30MinSlots(Time startTime, Time endTime, Map<String, Integer> bookedCountMap) {
        Map<String, Boolean> slots = new Map<String, Boolean>();
        
        Datetime current = Datetime.newInstance(Date.today(), startTime);
        Datetime endDT   = Datetime.newInstance(Date.today(), endTime);
        
        while (current < endDT) {
            Datetime nextSlot = current.addMinutes(30);
            
            String bookingKey = current.format('HH:mm') + '-' + nextSlot.format('HH:mm');
            Integer booked = bookedCountMap.containsKey(bookingKey) ? bookedCountMap.get(bookingKey) : 0;
            
            Boolean isAvailable = (booked == 0);
            
            slots.put(current.format('hh:mm a'), isAvailable);
            
            current = nextSlot;
        }
        return slots;
    }
    
    public class SlotWrapper {
        @AuraEnabled public Map<String, Boolean> stime;
        public SlotWrapper(Map<String, Boolean> schtime) {
            this.stime = schtime;
        }
    }
}