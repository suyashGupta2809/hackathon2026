public class createPatient {

    public class patientInputs{
        @InvocableVariable(required=true)
        public String PatientName;

        @InvocableVariable(required=true)
        public String PatientEmail;

        @InvocableVariable(required=true)
        public Id PatientPassword;
    }

    public class patientOutputs {
        @InvocableVariable
        public String status;

        @InvocableVariable
        public String message;

       
    }

    @InvocableMethod(label='Create patient')
    public static List<patientOutputs> createAccount(List<patientInputs> inputs) {

        List<patientOutputs> outputList = new List<patientOutputs>();

        for(patientInputs inp : inputs){
            patientOutputs out = new patientOutputs();

            try {
                Id rtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
                Account acc = new Account();
                acc.Name = inp.PatientName;
                // acc.Email = inp.PatientEmail;
                acc.RecordTypeId = rtId;
                // acc.Password = inp.PatientPassword;

                insert acc;

                out.status = 'SUCCESS';
                out.message = 'patient is created.';

            } catch(Exception e){
                out.status = 'FAILURE';
                out.message = 'patient creation failed';
            }

            outputList.add(out);
        }

        return outputList;
    }
}