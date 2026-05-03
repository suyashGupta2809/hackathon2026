@JsonAccess(serializable='always' deserializable='always')
global class SlotRequest {
    @AuraEnabled
    @InvocableVariable
    global String accountId;

    @AuraEnabled
    @InvocableVariable
    global String practitionerId;

    @AuraEnabled
    @InvocableVariable
    global String selectedDate;

    @AuraEnabled
    @InvocableVariable
    global String selectedSlot;
}