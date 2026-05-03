@isTest
private class OncoAgentforceControllerTest {

    private class SuccessfulGateway extends OncoAgentforceController.AgentGateway {
        public override void validate(String agentApiName, String agentActionVersion) {
            System.assertEquals('Health_Care_Support', agentApiName);
            System.assertEquals('1.1.0', agentActionVersion);
        }

        public override OncoAgentforceController.AgentInvocationResult invoke(
            String userMessage,
            String sessionId,
            String agentApiName,
            String agentActionVersion
        ) {
            System.assertEquals(
                'Logged-in patient context:\n'
                + '- Patient person account id: 001000000000001AAA\n'
                + '- Use this id as the patient account for appointment booking and patient record lookups.\n'
                + '- Do not substitute the agent session user id for the patient.\n'
                + '\n'
                + 'Patient request:\n'
                + 'Need help with my next appointment',
                userMessage
            );
            System.assertEquals('existing-session', sessionId);
            System.assertEquals('Health_Care_Support', agentApiName);
            System.assertEquals('1.1.0', agentActionVersion);

            return OncoAgentforceController.createSuccessResult(
                '{"type":"Text","value":"I can help you reschedule that follow-up."}',
                'next-session'
            );
        }
    }

    private class PlainTextGateway extends OncoAgentforceController.AgentGateway {
        public override void validate(String agentApiName, String agentActionVersion) {
            // No-op for tests that don't exercise availability checks.
        }

        public override OncoAgentforceController.AgentInvocationResult invoke(
            String userMessage,
            String sessionId,
            String agentApiName,
            String agentActionVersion
        ) {
            return OncoAgentforceController.createSuccessResult(
                'Plain text reply',
                'plain-session'
            );
        }
    }

    private class FailedGateway extends OncoAgentforceController.AgentGateway {
        public override void validate(String agentApiName, String agentActionVersion) {
            throw new AuraHandledException(
                'Agent configuration data not found for actionName: ' + agentApiName
            );
        }

        public override OncoAgentforceController.AgentInvocationResult invoke(
            String userMessage,
            String sessionId,
            String agentApiName,
            String agentActionVersion
        ) {
            return OncoAgentforceController.createFailureResult(
                'Agentforce is unavailable right now.'
            );
        }
    }

    @isTest
    static void testSendMessageParsesStructuredAgentResponses() {
        OncoAgentforceController.gateway = new SuccessfulGateway();

        OncoAgentforceController.ChatResponse response =
            OncoAgentforceController.sendMessage(
                'Need help with my next appointment',
                'existing-session',
                'Health_Care_Support',
                '1.1.0',
                '001000000000001AAA'
            );

        System.assertEquals(true, response.success);
        System.assertEquals('next-session', response.sessionId);
        System.assertEquals(
            'I can help you reschedule that follow-up.',
            response.agentMessage
        );
        System.assertEquals(
            '{"type":"Text","value":"I can help you reschedule that follow-up."}',
            response.rawAgentResponse
        );
    }

    @isTest
    static void testSendMessageFallsBackToPlainTextResponses() {
        OncoAgentforceController.gateway = new PlainTextGateway();

        OncoAgentforceController.ChatResponse response =
            OncoAgentforceController.sendMessage(
                'Share my care plan summary',
                null,
                null,
                null,
                null
            );

        System.assertEquals(true, response.success);
        System.assertEquals('plain-session', response.sessionId);
        System.assertEquals('Plain text reply', response.agentMessage);
    }

    @isTest
    static void testExtractDisplayMessageHandlesNestedInformMessagePayloads() {
        String rawPayload =
            '{"type":"InformMessage","value":{"message":"Sorry, I can\'t assist with that right now."}}';

        System.assertEquals(
            'Sorry, I can\'t assist with that right now.',
            OncoAgentforceController.extractDisplayMessage(rawPayload)
        );
    }

    @isTest
    static void testExtractDisplayMessageHandlesStringWrappedJsonPayloads() {
        String rawPayload =
            '"{\\"type\\":\\"InformMessage\\",\\"value\\":{\\"message\\":\\"Agent is ready.\\"}}"';

        System.assertEquals(
            'Agent is ready.',
            OncoAgentforceController.extractDisplayMessage(rawPayload)
        );
    }

    @isTest
    static void testSendMessageReturnsFriendlyValidationAndFailureMessages() {
        OncoAgentforceController.ChatResponse blankMessageResponse =
            OncoAgentforceController.sendMessage('   ', null, null, null, null);

        System.assertEquals(false, blankMessageResponse.success);
        System.assertEquals(
            'Enter a message before sending it to the assistant.',
            blankMessageResponse.errorMessage
        );

        OncoAgentforceController.gateway = new FailedGateway();

        OncoAgentforceController.ChatResponse failedResponse =
            OncoAgentforceController.sendMessage(
                'Review my latest labs',
                null,
                null,
                null,
                null
            );

        System.assertEquals(false, failedResponse.success);
        System.assertEquals(
            'Agentforce is unavailable right now.',
            failedResponse.errorMessage
        );
    }

    @isTest
    static void testGetAgentAvailabilityUsesConfiguredActionVersion() {
        OncoAgentforceController.gateway = new SuccessfulGateway();

        OncoAgentforceController.AgentAvailability availability =
            OncoAgentforceController.getAgentAvailability(
                'Health_Care_Support',
                '1.1.0'
            );

        System.assertEquals(true, availability.available);
        System.assertEquals('', availability.message);
    }

    @isTest
    static void testBuildAgentUserMessageIncludesPatientAccountContext() {
        String enrichedMessage = OncoAgentforceController.buildAgentUserMessage(
            'Book my follow-up visit',
            '001000000000001AAA'
        );

        System.assert(enrichedMessage.contains('Patient person account id: 001000000000001AAA'));
        System.assert(enrichedMessage.endsWith('Book my follow-up visit'));
    }

    @isTest
    static void testNormalizeAgentErrorMessageForMissingRecord() {
        String normalizedMessage = OncoAgentforceController.normalizeAgentErrorMessage(
            'The care assistant could not complete the request: (Error:[code=MISSING_RECORD, message=Agent configuration data not found for actionName: Health_Care_Support])',
            'Health_Care_Support',
            '1.1.0'
        );

        System.assert(
            normalizedMessage.contains('Action version: 1.1.0'),
            'The normalized message should call out the configured action version.'
        );
        System.assert(
            normalizedMessage.contains('Health_Care_Support'),
            'The normalized message should still identify the agent API name.'
        );
    }

    @isTest
    static void testGetAgentAvailabilityReturnsFriendlyFailureMessage() {
        OncoAgentforceController.gateway = new FailedGateway();

        OncoAgentforceController.AgentAvailability availability =
            OncoAgentforceController.getAgentAvailability(
                'Health_Care_Support',
                '1.1.0'
            );

        System.assertEquals(false, availability.available);
        System.assert(
            availability.message.contains('Action version: 1.1.0'),
            'The availability message should help diagnose the agent version wiring.'
        );
    }
}
