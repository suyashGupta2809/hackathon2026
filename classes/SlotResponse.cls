@JsonAccess(serializable='always' deserializable='always')
global class SlotResponse {
    @AuraEnabled
    global String practitionerId;

    @AuraEnabled
    global String patientId;

    @AuraEnabled
    global String selectedDate;

    @AuraEnabled
    global String selectedSlot;

    @AuraEnabled
    global Boolean slotConfirmed;
}