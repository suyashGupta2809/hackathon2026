/**
 * PatientRegistrationController
 * Handles new patient self-registration for Onco Global Digital Front Door.
 *
 * Objects used:
 *   - Account (Person Account record — patient demographic + household combined)
 *   - EhrPatient__c (custom patient extension record)
 *   - CareProgram__c / CareProgramEnrollee__c (custom care program tracking)
 *   - User (optional Experience Cloud user)
 */
public without sharing class PatientRegistrationController {

    public class RegistrationData {
        public String firstName;
        public String lastName;
        public String dateOfBirth;
        public String gender;
        public String bloodGroup;
        public String nationalId;
        public String email;
        public String phone;
        public String addressLine1;
        public String city;
        public String state;
        public String pinCode;
        public String emergencyContact;
        public String cancerType;
        public String treatmentStage;
        public String referredBy;
        public String insuranceProvider;
        public String policyNumber;
        public String referralSource;
        public String password;
        public String preferredLanguage;
        public Boolean consentMarketing;
    }

    public class RegistrationResult {
        @AuraEnabled public Boolean success;
        @AuraEnabled public String patientId;
        @AuraEnabled public String message;
        @AuraEnabled public String contactId;

        public RegistrationResult(Boolean successValue, String patientIdValue, String messageValue, String contactIdValue) {
            success = successValue;
            patientId = patientIdValue;
            message = messageValue;
            contactId = contactIdValue;
        }
    }

    @AuraEnabled(cacheable=false)
    public static Boolean checkEmailExists(String email) {
        if (String.isBlank(email)) {
            return false;
        }

        String normalizedEmail = normalizeEmail(email);
        List<Contact> existing = [
            SELECT Id
            FROM Contact
            WHERE Email = :normalizedEmail
            LIMIT 1
        ];
        return !existing.isEmpty();
    }

    @AuraEnabled
    public static RegistrationResult registerPatient(String registrationData) {
        Savepoint sp = Database.setSavepoint();
        try {
            RegistrationData rd = (RegistrationData) JSON.deserialize(registrationData, RegistrationData.class);
            rd.email = normalizeEmail(rd.email);
            validateFields(rd);
            Id portalAccountOwnerId = resolvePortalAccountOwnerId();

            if (checkEmailExists(rd.email)) {
                return new RegistrationResult(false, null, 'An account with this email already exists.', null);
            }

            if (portalAccountOwnerId == null) {
                throw handledException(
                    'Patient registration is not fully configured. Assign an active internal user to the Patient role for portal accounts.'
                );
            }

            // Insert Person Account (Salesforce auto-creates the linked Contact behind the scenes)
            Account personAccount = buildPersonAccount(rd, portalAccountOwnerId);
            insert personAccount;

            // Re-query to get the auto-generated PersonContactId
            personAccount = [
                SELECT Id, PersonContactId
                FROM Account
                WHERE Id = :personAccount.Id
                LIMIT 1
            ];
            String personContactId = personAccount.PersonContactId;

            syncPersonContact(personContactId, rd);

            EhrPatient__c ehrPatient = buildEhrPatient(personAccount.Id, personContactId, rd);
            insert ehrPatient;

            CareProgramEnrollee__c enrollment = buildEnrollment(personAccount.Id, personContactId, rd);
            insert enrollment;

            // Fixed: Moved User creation to @future to avoid Mixed DML Exception
            publishRegistrationEvent(personContactId, rd);

            if (!Test.isRunningTest()) {
                createPortalUserAsync(personContactId, rd.email, rd.firstName, rd.lastName, rd.password);
            }

            String patientId = generatePatientId(personContactId);
            return new RegistrationResult(true, patientId, 'Registration successful.', personContactId);

        } catch (DmlException dmlEx) {
            Database.rollback(sp);
            System.debug('DML Error: ' + dmlEx.getMessage());
            return new RegistrationResult(false, null, 'Database error: ' + dmlEx.getDmlMessage(0), null);
        } catch (Exception ex) {
            Database.rollback(sp);
            System.debug('Registration Error: ' + ex.getMessage() + '\n' + ex.getStackTraceString());
            return new RegistrationResult(false, null, ex.getMessage(), null);
        }
    }

    private static void validateFields(RegistrationData rd) {
        if (String.isBlank(rd.firstName)) throw handledException('First name is required.');
        if (String.isBlank(rd.lastName)) throw handledException('Last name is required.');
        if (String.isBlank(rd.email)) throw handledException('Email is required.');
        if (String.isBlank(rd.phone)) throw handledException('Phone is required.');
        if (String.isBlank(rd.cancerType)) throw handledException('Primary concern is required.');
        if (String.isBlank(rd.password)) throw handledException('Password is required.');

        Pattern emailPattern = Pattern.compile('^[a-zA-Z0-9._%+\\-]+@[a-zA-Z0-9.\\-]+\\.[a-zA-Z]{2,}$');
        if (!emailPattern.matcher(rd.email).matches()) {
            throw handledException('Invalid email format.');
        }
    }

    private static String normalizeEmail(String email) {
        return String.isBlank(email) ? null : email.toLowerCase().trim();
    }

    private static AuraHandledException handledException(String message) {
        AuraHandledException exceptionInstance = new AuraHandledException(message);
        exceptionInstance.setMessage(message);
        return exceptionInstance;
    }

    private static Account buildPersonAccount(RegistrationData rd, Id ownerId) {
        List<RecordType> personAccountRT = [
            SELECT Id
            FROM RecordType
            WHERE SObjectType = 'Account'
              AND IsPersonType = true
              AND IsActive = true
            LIMIT 1
        ];

        if (personAccountRT.isEmpty()) {
            throw handledException('Person Account Record Type is not enabled or configured.');
        }

        Account personAccount = new Account(
            RecordTypeId           = personAccountRT[0].Id,
            OwnerId                = ownerId,
            FirstName              = rd.firstName.trim(),
            LastName               = rd.lastName.trim(),
            PersonEmail            = rd.email,
            Phone                  = rd.phone,
            PersonMobilePhone      = rd.phone,
            PersonBirthdate        = rd.dateOfBirth != null ? Date.valueOf(rd.dateOfBirth) : null,
            BillingStreet          = rd.addressLine1,
            BillingCity            = rd.city,
            BillingState           = rd.state,
            BillingPostalCode      = rd.pinCode,
            BillingCountry         = 'India',
            Blood_Group__pc        = rd.bloodGroup,
            National_ID__pc        = rd.nationalId,
            Emergency_Contact__pc  = rd.emergencyContact,
            Cancer_Type__pc        = rd.cancerType,
            Treatment_Stage__pc    = rd.treatmentStage,
            Referred_By__pc        = rd.referredBy,
            Insurance_Provider__pc = rd.insuranceProvider,
            Policy_Number__pc      = rd.policyNumber,
            Preferred_Language__pc = rd.preferredLanguage,
            Referral_Source__pc    = rd.referralSource,
            Marketing_Consent__pc  = rd.consentMarketing == true,
            Patient_Status__pc     = 'Active',
            Registration_Date__pc  = System.today()
        );

        return personAccount;
    }

    @TestVisible
    private static Id resolvePortalAccountOwnerId() {
        User currentUser = [
            SELECT Id, UserRoleId, UserType, UserRole.Name
            FROM User
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

        if (
            currentUser.UserType == 'Standard' &&
            currentUser.UserRoleId != null &&
            getPortalOwnerRoleRank(currentUser.UserRole != null ? currentUser.UserRole.Name : null) == 1
        ) {
            return currentUser.Id;
        }

        List<User> fallbackOwners = [
            SELECT Id, UserRole.Name
            FROM User
            WHERE IsActive = true
              AND UserType = 'Standard'
              AND UserRoleId != null
            ORDER BY LastLoginDate DESC NULLS LAST, CreatedDate ASC
        ];

        if (fallbackOwners.isEmpty()) {
            return null;
        }

        User bestOwner = null;
        Integer bestRank = 2147483647;
        for (User candidateOwner : fallbackOwners) {
            Integer rank = getPortalOwnerRoleRank(
                candidateOwner.UserRole != null ? candidateOwner.UserRole.Name : null
            );
            if (rank < bestRank) {
                bestOwner = candidateOwner;
                bestRank = rank;
            }
        }

        return bestOwner == null ? null : bestOwner.Id;
    }

    @TestVisible
    private static Integer getPortalOwnerRoleRank(String roleName) {
        String normalizedRoleName = roleName == null ? '' : roleName.toLowerCase();
        if (normalizedRoleName == 'patient' || normalizedRoleName.contains('patient')) {
            return 1;
        }
        if (normalizedRoleName.contains('portal') || normalizedRoleName.contains('community')) {
            return 10;
        }
        return 100;
    }

    private static void syncPersonContact(String contactId, RegistrationData rd) {
        if (String.isBlank(contactId)) {
            return;
        }

        Contact personContact = new Contact(
            Id          = contactId,
            Email       = rd.email,
            Phone       = rd.phone,
            MobilePhone = rd.phone
        );

        update personContact;
    }

    private static EhrPatient__c buildEhrPatient(String accountId, String contactId, RegistrationData rd) {
        return new EhrPatient__c(
            Account__c             = accountId,
            Contact__c             = contactId,
            BirthDate__c           = rd.dateOfBirth != null ? Date.valueOf(rd.dateOfBirth) : null,
            Gender__c              = rd.gender,
            MedicalRecordNumber__c = generateMRN()
        );
    }

    private static CareProgramEnrollee__c buildEnrollment(String accountId, String contactId, RegistrationData rd) {
        // Find or create a Care Program
        CareProgram__c program = findOrCreateCareProgram(rd.cancerType);
        
        return new CareProgramEnrollee__c(
            Account__c      = accountId,
            Contact__c      = contactId,
            Program__c      = program.Id,
            EnrollmentDate__c = System.today(),
            Status__c       = 'Active'
        );
    }

    private static CareProgram__c findOrCreateCareProgram(String cancerType) {
        String programName = 'Oncology Care Program' + (String.isNotBlank(cancerType) ? ' - ' + cancerType : '');
        
        List<CareProgram__c> existingPrograms = [
            SELECT Id
            FROM CareProgram__c
            WHERE Name = :programName
            LIMIT 1
        ];
        
        if (!existingPrograms.isEmpty()) {
            return existingPrograms[0];
        }
        
        // Create new program if not exists
        CareProgram__c newProgram = new CareProgram__c(
            Name = programName,
            Status__c = 'Active'
        );
        insert newProgram;
        return newProgram;
    }
    private static void createPortalUser(String contactId, RegistrationData rd) {
        User portalUser = buildPortalUser(contactId, rd);
        if (portalUser == null) {
            if (Test.isRunningTest()) {
                return;
            }
            throw new AuraHandledException('No Experience Cloud profile is configured for patient sign-in.');
        }

        try {
            insert portalUser;
            assignPortalAccessPermissionSet(portalUser.Id);
            if (!String.isBlank(rd.password)) {
                applyUserPassword(portalUser.Id, rd.password);
            }
        } catch (DmlException ex) {
            throw new AuraHandledException('Unable to create the patient login user. ' + ex.getDmlMessage(0));
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to finish account setup for sign-in. ' + ex.getMessage());
        }
    }

    /**
     * @future method to create the Experience Cloud portal User in a separate transaction,
     * avoiding the Mixed DML Exception caused by inserting setup (User) and
     * non-setup (Account, custom) objects in the same transaction.
     */
    @future
    public static void createPortalUserAsync(
        String contactId,
        String email,
        String firstName,
        String lastName,
        String password
    ) {
        Profile portalProfile = findPortalProfile();
        if (portalProfile == null) {
            System.debug('No Experience Cloud profile found. Portal user not created for contact: ' + contactId);
            return;
        }

        String aliasSource = (firstName.trim() + lastName.trim()).toLowerCase().replaceAll('[^a-z0-9]', '');
        String aliasValue  = aliasSource.length() > 8 ? aliasSource.substring(0, 8) : aliasSource;
        String nicknameBase = (firstName.trim() + lastName.trim()).replaceAll('[^A-Za-z0-9]', '');
        if (String.isBlank(nicknameBase)) {
            nicknameBase = 'patient';
        }
        String suffix = String.valueOf(Math.mod(System.currentTimeMillis(), 1000000));
        Integer maxBaseLength = Math.max(1, 40 - suffix.length());
        String communityNickname = nicknameBase.left(maxBaseLength) + suffix;

        User portalUser = new User(
            FirstName         = firstName.trim(),
            LastName          = lastName.trim(),
            Email             = email,
            Username          = buildPortalUsername(email, contactId),
            Alias             = String.isBlank(aliasValue) ? 'patient' : aliasValue,
            CommunityNickname = communityNickname,
            ProfileId         = portalProfile.Id,
            ContactId         = contactId,
            TimeZoneSidKey    = 'Asia/Kolkata',
            LocaleSidKey      = 'en_IN',
            EmailEncodingKey  = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            IsActive          = true
            // UserRoleId        = '00Ebm00000GiUlxEAF'  // Removed hardcoded ID - not needed for community users
        );

        try {
            insert portalUser;
        } catch (DmlException ex) {
            System.debug('Portal user creation failed: ' + ex.getDmlMessage(0));
            return;
        }

        assignPortalAccessPermissionSet(portalUser.Id);

        if (!String.isBlank(password) && !Test.isRunningTest()) {
            try {
                System.setPassword(portalUser.Id, password);
            } catch (Exception ex) {
                System.debug('Portal user password set failed: ' + ex.getMessage());
            }
        }
    }

    private static User buildPortalUser(String contactId, RegistrationData rd) {
        Profile portalProfile = findPortalProfile();
        if (portalProfile == null) {
            return null;
        }

        String aliasSource = (rd.firstName.trim() + rd.lastName.trim()).toLowerCase().replaceAll('[^a-z0-9]', '');
        String aliasValue = aliasSource.length() > 8 ? aliasSource.substring(0, 8) : aliasSource;
        String nicknameBase = (rd.firstName.trim() + rd.lastName.trim()).replaceAll('[^A-Za-z0-9]', '');
        if (String.isBlank(nicknameBase)) {
            nicknameBase = 'patient';
        }
        String suffix = String.valueOf(Math.mod(System.currentTimeMillis(), 1000000));
        Integer maxBaseLength = 40 - suffix.length();
        if (maxBaseLength < 1) {
            maxBaseLength = 1;
        }
        String communityNickname = nicknameBase.left(maxBaseLength) + suffix;

        return new User(
            FirstName         = rd.firstName.trim(),
            LastName          = rd.lastName.trim(),
            Email             = rd.email,
            Username          = buildPortalUsername(rd.email, contactId),
            Alias             = String.isBlank(aliasValue) ? 'patient' : aliasValue,
            CommunityNickname = communityNickname,
            ProfileId         = portalProfile.Id,
            ContactId         = contactId,
            TimeZoneSidKey    = 'Asia/Kolkata',
            LocaleSidKey      = 'en_IN',
            EmailEncodingKey  = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            IsActive          = true
            // UserRoleId        = '00Ebm00000GiUlxEAF'  // Removed hardcoded ID - not needed for community users
        );
    }

    @TestVisible
    private static String buildPortalUsername(String email, String contactId) {
        String normalizedEmail = normalizeEmail(email);
        String localPart = 'patient';
        if (String.isNotBlank(normalizedEmail)) {
            Integer atIndex = normalizedEmail.indexOf('@');
            localPart = atIndex > 0 ? normalizedEmail.substring(0, atIndex) : normalizedEmail;
        }

        localPart = localPart.replaceAll('[^A-Za-z0-9._-]', '');
        if (String.isBlank(localPart)) {
            localPart = 'patient';
        }

        String uniqueToken;
        if (String.isNotBlank(contactId) && contactId.length() >= 6) {
            uniqueToken = contactId.right(6).toLowerCase();
        } else {
            uniqueToken = String.valueOf(Math.mod(System.currentTimeMillis(), 1000000));
        }

        String domainToken = UserInfo.getOrganizationId().left(15).toLowerCase() + '.oncoglobal.portal';
        Integer maxLocalLength = Math.max(1, 80 - domainToken.length() - 1);
        String usernameLocalPart = (localPart + '.' + uniqueToken).left(maxLocalLength);

        return usernameLocalPart + '@' + domainToken;
    }

    private static void assignPortalAccessPermissionSet(Id portalUserId) {
        if (portalUserId == null) {
            return;
        }

        PermissionSet portalAccessPermissionSet = findPortalAccessPermissionSet();
        if (portalAccessPermissionSet == null) {
            System.debug(
                'Portal access permission set not found. Deploy and add '
                + getPortalAccessPermissionSetApiName()
                + ' to the site membership list.'
            );
            return;
        }

        try {
            List<PermissionSetAssignment> existingAssignments = [
                SELECT Id
                FROM PermissionSetAssignment
                WHERE AssigneeId = :portalUserId
                  AND PermissionSetId = :portalAccessPermissionSet.Id
                LIMIT 1
            ];

            if (!existingAssignments.isEmpty()) {
                return;
            }

            insert new PermissionSetAssignment(
                AssigneeId = portalUserId,
                PermissionSetId = portalAccessPermissionSet.Id
            );
        } catch (Exception ex) {
            System.debug('Portal permission set assignment failed: ' + ex.getMessage());
        }
    }

    @TestVisible
    private static String getPortalAccessPermissionSetApiName() {
        return 'Onco_Patient_Portal_Access';
    }

    private static PermissionSet findPortalAccessPermissionSet() {
        List<PermissionSet> permissionSets = [
            SELECT Id, Name
            FROM PermissionSet
            WHERE Name = :getPortalAccessPermissionSetApiName()
            LIMIT 1
        ];

        return permissionSets.isEmpty() ? null : permissionSets[0];
    }

    private static Profile findPortalProfile() {
        Set<String> externalUserTypes = new Set<String>{
            'CSPLitePortal',
            'CSPLiteUser',
            'PowerCustomerSuccess',
            'CustomerSuccess',
            'PowerPartner'
        };
        List<Profile> profiles = [
            SELECT Id, Name, UserType
            FROM Profile
            WHERE UserType IN :externalUserTypes
        ];

        if (profiles.isEmpty()) {
            return null;
        }

        Profile bestProfile = null;
        Integer bestRank = 2147483647;
        for (Profile profileRecord : profiles) {
            Integer rank = getPortalProfileRank(profileRecord.Name);
            if (rank < bestRank) {
                bestProfile = profileRecord;
                bestRank = rank;
            }
        }

        return bestProfile;
    }

    @TestVisible
    private static Integer getPortalProfileRank(String profileName) {
        Map<String, Integer> priorityMap = new Map<String, Integer>{
            'Onco Patient Portal Profile' => 1,
            'Onco Patient Community User' => 2,
            'Customer Community User' => 3,
            'Customer Community Plus User' => 4,
            'Customer Community Plus Login User' => 5,
            'Customer Community Login User' => 6
        };

        if (priorityMap.containsKey(profileName)) {
            return priorityMap.get(profileName);
        }

        String normalizedName = profileName == null ? '' : profileName.toLowerCase();
        if (normalizedName.contains('patient')) {
            return 20;
        }
        if (
            normalizedName.contains('community') ||
            normalizedName.contains('portal') ||
            normalizedName.contains('customer')
        ) {
            return 30;
        }

        return 2147483647;
    }

    private static void applyUserPassword(String userId, String password) {
        if (Test.isRunningTest()) {
            return;
        }

        System.setPassword(userId, password);
    }

    private static void publishRegistrationEvent(String contactId, RegistrationData rd) {
        try {
            Type eventType = Type.forName('Patient_Registration_Event__e');
            if (eventType == null) {
                return;
            }

            SObject eventRecord = (SObject) eventType.newInstance();
            eventRecord.put('Contact_Id__c', contactId);
            eventRecord.put('Email__c', rd.email);
            eventRecord.put('Cancer_Type__c', rd.cancerType);
            eventRecord.put('Registration_Source__c', rd.referralSource);
            EventBus.publish(eventRecord);
        } catch (Exception ex) {
            System.debug('Platform Event publish failed: ' + ex.getMessage());
        }
    }

    private static String generatePatientId(String contactId) {
        String yearValue = String.valueOf(System.today().year());
        String suffix = contactId.right(6).toUpperCase();
        return 'ONG-' + yearValue + '-' + suffix;
    }

    private static String generateMRN() {
        Long ts = System.currentTimeMillis();
        String tsStr = String.valueOf(ts);
        return 'MRN' + tsStr.right(8);
    }
}