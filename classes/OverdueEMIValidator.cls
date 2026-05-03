public class OverdueEMIValidator {

    public class Input {
        @InvocableVariable(required=true)
        public String loanAccountId;
    }

    public class Output {
        @InvocableVariable
        public Integer overdueCount;

        @InvocableVariable
        public Decimal totalOverdueAmount;

        @InvocableVariable
        public String overdueMessage;
    }

    @InvocableMethod
    public static List<Output> flagOverdueEMIs(List<Input> inputs){

        List<Output> results = new List<Output>();

        for(Input inp : inputs){

            List<EMI_Schedule_Object__c> emis = [
                SELECT Id, EMI_Amount__c, Due_Date__c, Payment_Status__c
                FROM EMI_Schedule_Object__c
                WHERE Loan_Account__c = :inp.loanAccountId
                AND Payment_Status__c = 'Pending'
                AND Due_Date__c < TODAY
            ];

            Integer count = emis.size();
            Decimal total = 0;

            for(EMI_Schedule_Object__c e : emis){
                total += e.EMI_Amount__c;
                e.Payment_Status__c = 'Overdue';
            }

            if(!emis.isEmpty()){
                update emis;
            }

            Output out = new Output();
            out.overdueCount = count;
            out.totalOverdueAmount = total;

            if(count == 0){
                out.overdueMessage = 'No overdue EMIs found.';
            } else {
                out.overdueMessage = 'You have ' + count + ' overdue EMIs.';
            }

            results.add(out);
        }

        return results;
    }
}