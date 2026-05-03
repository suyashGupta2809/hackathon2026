/**
 * OncoLoginController
 * Handles patient portal authentication via email-based login and redirects to home page with Person Account context.
 */
public without sharing class OncoLoginController {

    @AuraEnabled
    public static LoginResult loginWithGmail(String gmail, String password, String startUrl) {
        try {
            String normalizedEmail = normalizeEmail(gmail);

            // Validate inputs
            validateLoginInputs(normalizedEmail, password);

            // Find and validate Person Account
            Account personAccount = findPersonAccountByEmail(normalizedEmail);
            if (personAccount == null) {
                return new LoginResult(false, 'No patient account found for this email address. Please contact support.');
            }

            // Find associated User
            User associatedUser = findUserForPersonAccount(personAccount);
            if (associatedUser == null) {
                return new LoginResult(false, 'No user account found. Please contact support.');
            }

            // Perform login
            String safeStartUrl = sanitiseStartUrl(startUrl);
            PageReference loginPage = Site.login(associatedUser.Username, password, safeStartUrl);

            if (loginPage != null) {
                return new LoginResult(
                    true,
                    'Login successful',
                    loginPage.getUrl(),
                    personAccount.Id,
                    personAccount.Name,
                    personAccount.FirstName,
                    personAccount.LastName
                );
            }

            return new LoginResult(false, 'Invalid password.');
        } catch (Exception ex) {
            return handleLoginException(ex);
        }
    }

    // Wrapper class for login results
    public class LoginResult {
        @AuraEnabled public Boolean success;
        @AuraEnabled public String message;
        @AuraEnabled public String redirectUrl;
        @AuraEnabled public String accountId;
        @AuraEnabled public String accountName;
        @AuraEnabled public String firstName;
        @AuraEnabled public String lastName;

        public LoginResult(Boolean success, String message) {
            this.success = success;
            this.message = message;
            this.redirectUrl = null;
            this.accountId = null;
            this.accountName = null;
            this.firstName = null;
            this.lastName = null;
        }

        public LoginResult(Boolean success, String message, String redirectUrl,
                          String accountId, String accountName, String firstName, String lastName) {
            this.success = success;
            this.message = message;
            this.redirectUrl = redirectUrl;
            this.accountId = accountId;
            this.accountName = accountName;
            this.firstName = firstName;
            this.lastName = lastName;
        }
    }

    private static void validateLoginInputs(String gmail, String password) {
        if (String.isBlank(gmail) || String.isBlank(password)) {
            throw handledException('Email and password are required.');
        }

        if (!isValidEmail(gmail)) {
            throw handledException('Please enter a valid email address.');
        }
    }

    private static LoginResult handleLoginException(Exception ex) {
        System.debug(LoggingLevel.ERROR, 'OncoLoginController.loginWithGmail error: ' + ex.getMessage());

        if (ex instanceof AuraHandledException) {
            return new LoginResult(false, ex.getMessage());
        }

        String errorMessage = ex.getMessage() == null ? '' : ex.getMessage().toLowerCase();

        if (errorMessage.contains('login attempt has failed') ||
            errorMessage.contains('username and password are correct') ||
            errorMessage.contains('invalid username or password')) {
            return new LoginResult(false, 'Invalid password.');
        }

        if (errorMessage.contains('locked')) {
            return new LoginResult(false, 'Your account is locked. Reset your password or contact support.');
        }

        if (errorMessage.contains('not enabled for this site') ||
            errorMessage.contains('not a valid user for this site') ||
            errorMessage.contains('contact your site administrator') ||
            errorMessage.contains('not a member of this community')) {
            return new LoginResult(false, 'Your account exists, but it is not enabled for this patient portal. Please contact support.');
        }

        if (errorMessage.contains('inactive') ||
            errorMessage.contains('frozen') ||
            errorMessage.contains('deactivated')) {
            return new LoginResult(false, 'Your account is inactive. Contact support.');
        }

        if (errorMessage.contains('password expired') ||
            errorMessage.contains('reset your password') ||
            errorMessage.contains('password must be reset')) {
            return new LoginResult(false, 'Your password must be reset before you can sign in.');
        }

        return new LoginResult(false, 'Login failed: ' + ex.getMessage());
    }

    private static Boolean isValidEmail(String email) {
        if (String.isBlank(email)) {
            return false;
        }
        String emailRegex = '^[a-zA-Z0-9._%+\\-]+@[a-zA-Z0-9.\\-]+\\.[a-zA-Z]{2,}$';
        Pattern emailPattern = Pattern.compile(emailRegex);
        Matcher emailMatcher = emailPattern.matcher(email.toLowerCase());
        return emailMatcher.matches();
    }

    private static String normalizeEmail(String email) {
        return String.isBlank(email) ? null : email.toLowerCase().trim();
    }

    private static Account findPersonAccountByEmail(String email) {
        // Check CRUD permissions
        if (shouldEnforceObjectReadAccess() && !Schema.sObjectType.Account.isAccessible()) {
            throw handledException('Insufficient permissions to access patient accounts.');
        }

        List<Account> accounts = [
            SELECT Id, Name, FirstName, LastName, PersonEmail, PersonContactId
            FROM Account
            WHERE PersonEmail = :email
              AND IsPersonAccount = true
              AND PersonContactId != null
            LIMIT 1
        ];
        return accounts.isEmpty() ? null : accounts[0];
    }

    private static User findUserForPersonAccount(Account personAccount) {
        if (personAccount == null) {
            return null;
        }

        User matchedUser = findUserByContactId(personAccount.PersonContactId);
        if (matchedUser != null) {
            return matchedUser;
        }

        return findUserByAccountId(personAccount.Id);
    }

    private static User findUserByContactId(String contactId) {
        if (String.isBlank(contactId)) {
            return null;
        }

        // Check CRUD permissions
        if (shouldEnforceObjectReadAccess() && !Schema.sObjectType.User.isAccessible()) {
            throw handledException('Insufficient permissions to access user accounts.');
        }

        List<User> users = [
            SELECT Id, Username, IsActive, ContactId
            FROM User
            WHERE ContactId = :contactId
              AND IsActive = true
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        return users.isEmpty() ? null : users[0];
    }

    private static User findUserByAccountId(String accountId) {
        if (String.isBlank(accountId)) {
            return null;
        }

        // Check CRUD permissions
        if (shouldEnforceObjectReadAccess() && !Schema.sObjectType.User.isAccessible()) {
            throw handledException('Insufficient permissions to access user accounts.');
        }

        List<User> users = [
            SELECT Id, Username, IsActive
            FROM User
            WHERE AccountId = :accountId
              AND IsActive = true
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        return users.isEmpty() ? null : users[0];
    }

    private static String sanitiseStartUrl(String url) {
        if (String.isBlank(url)) {
            return '/s/';
        }

        if (!url.startsWith('/')) {
            return '/s/';
        }

        if (url.containsIgnoreCase('http://') || url.containsIgnoreCase('https://')) {
            return '/s/';
        }

        return url;
    }

    @TestVisible
    private static Boolean shouldEnforceObjectReadAccess(String userType) {
        return userType != 'Guest';
    }

    private static Boolean shouldEnforceObjectReadAccess() {
        return shouldEnforceObjectReadAccess(UserInfo.getUserType());
    }

    private static AuraHandledException handledException(String message) {
        AuraHandledException exceptionInstance = new AuraHandledException(message);
        exceptionInstance.setMessage(message);
        return exceptionInstance;
    }
}