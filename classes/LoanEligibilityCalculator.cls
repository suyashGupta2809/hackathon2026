public class LoanEligibilityCalculator {

    public class Input {
        @InvocableVariable(required=true)
        public Decimal monthlyIncome;

        @InvocableVariable(required=true)
        public Integer creditScore;
    }

    public class Output {
        @InvocableVariable
        public Decimal maxLoanAmount;

        @InvocableVariable
        public String eligibilityTier;
    }

    @InvocableMethod
    public static List<Output> calculateEligibility(List<Input> inputs) {

        List<Output> results = new List<Output>();

        for(Input inp : inputs){
            Output out = new Output();

            if(inp.creditScore >= 750 && inp.monthlyIncome >= 50000){
                out.eligibilityTier = 'Gold';
                out.maxLoanAmount = inp.monthlyIncome * 60;
            }
            else if(inp.creditScore >= 700 && inp.monthlyIncome >= 30000){
                out.eligibilityTier = 'Silver';
                out.maxLoanAmount = inp.monthlyIncome * 40;
            }
            else if(inp.creditScore >= 650 && inp.monthlyIncome >= 20000){
                out.eligibilityTier = 'Standard';
                out.maxLoanAmount = inp.monthlyIncome * 20;
            }
            else{
                out.eligibilityTier = 'Not Eligible';
                out.maxLoanAmount = 0;
            }

            results.add(out);
        }

        return results;
    }
}