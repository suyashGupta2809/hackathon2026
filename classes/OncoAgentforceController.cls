public with sharing class OncoAgentforceController {
    private static final String DEFAULT_AGENT_API_NAME = 'Health_Care_Support';
    private static final String DEFAULT_AGENT_ACTION_VERSION = '1.1.0';
    private static final String AGENT_SETUP_MESSAGE =
        'Care concierge could not initialize the configured Agentforce action. '
        + 'Please verify the agent API name and action version on this page.';

    public class ChatResponse {
        @AuraEnabled public Boolean success;
        @AuraEnabled public String sessionId;
        @AuraEnabled public String agentMessage;
        @AuraEnabled public String rawAgentResponse;
        @AuraEnabled public String errorMessage;
        @AuraEnabled public String messageType;
    }

    public class AgentAvailability {
        @AuraEnabled public Boolean available;
        @AuraEnabled public String apiName;
        @AuraEnabled public String message;
    }

    public class AgentInvocationResult {
        public Boolean success;
        public String sessionId;
        public String rawAgentResponse;
        public String errorMessage;
        public String messageType;
    }

    private class AgentMessagePayload {
        public String type;
        public String value;
    }

    @TestVisible
    private static AgentGateway gateway = new AgentGateway();

    @AuraEnabled(cacheable=true)
    public static AgentAvailability getAgentAvailability(
        String agentApiName,
        String agentActionVersion
    ) {
        String resolvedAgentApiName = resolveAgentApiName(agentApiName);
        String resolvedAgentActionVersion = resolveAgentActionVersion(agentActionVersion);

        try {
            gateway.validate(resolvedAgentApiName, resolvedAgentActionVersion);

            AgentAvailability availability = new AgentAvailability();
            availability.available = true;
            availability.apiName = resolvedAgentApiName;
            availability.message = '';
            return availability;
        } catch (Exception e) {
            AgentAvailability availability = new AgentAvailability();
            availability.available = false;
            availability.apiName = resolvedAgentApiName;
            availability.message = normalizeAgentErrorMessage(
                e.getMessage(),
                resolvedAgentApiName,
                resolvedAgentActionVersion
            );
            return availability;
        }
    }

    @AuraEnabled
    public static ChatResponse sendMessage(
        String userMessage,
        String sessionId,
        String agentApiName,
        String agentActionVersion,
        String patientAccountId
    ) {
        ChatResponse response = new ChatResponse();
        String trimmedMessage = userMessage == null ? '' : userMessage.trim();

        if (String.isBlank(trimmedMessage)) {
            response.success = false;
            response.errorMessage = 'Enter a message before sending it to the assistant.';
            return response;
        }

        String resolvedAgentApiName = resolveAgentApiName(agentApiName);
        String resolvedAgentActionVersion = resolveAgentActionVersion(agentActionVersion);

        try {
            AgentInvocationResult invocationResult = gateway.invoke(
                buildAgentUserMessage(trimmedMessage, patientAccountId),
                sessionId,
                resolvedAgentApiName,
                resolvedAgentActionVersion
            );

            response.success = invocationResult.success;
            response.sessionId = invocationResult.sessionId;
            response.rawAgentResponse = invocationResult.rawAgentResponse;
            response.errorMessage = invocationResult.errorMessage;
            response.messageType = invocationResult.messageType;
            response.agentMessage = extractDisplayMessage(invocationResult.rawAgentResponse);

            if (response.success && String.isBlank(response.agentMessage)) {
                response.agentMessage =
                    'The care assistant finished the request but did not return any text.';
            }
        } catch (Exception e) {
            response.success = false;
            response.errorMessage = normalizeAgentErrorMessage(
                'We could not reach the care assistant right now. ' + e.getMessage(),
                resolvedAgentApiName,
                resolvedAgentActionVersion
            );
        }

        return response;
    }

    @TestVisible
    private static String buildAgentUserMessage(String userMessage, String patientAccountId) {
        String trimmedMessage = userMessage == null ? '' : userMessage.trim();
        if (String.isBlank(trimmedMessage) || String.isBlank(patientAccountId)) {
            return trimmedMessage;
        }

        return 'Logged-in patient context:' + '\n'
            + '- Patient person account id: ' + patientAccountId.trim() + '\n'
            + '- Use this id as the patient account for appointment booking and patient record lookups.' + '\n'
            + '- Do not substitute the agent session user id for the patient.' + '\n'
            + '\n'
            + 'Patient request:' + '\n'
            + trimmedMessage;
    }

    @TestVisible
    private static String resolveAgentApiName(String agentApiName) {
        return String.isNotBlank(agentApiName)
            ? agentApiName.trim()
            : DEFAULT_AGENT_API_NAME;
    }

    @TestVisible
    private static String resolveAgentActionVersion(String agentActionVersion) {
        return String.isNotBlank(agentActionVersion)
            ? agentActionVersion.trim()
            : DEFAULT_AGENT_ACTION_VERSION;
    }

    @TestVisible
    private static String extractDisplayMessage(String rawAgentResponse) {
        if (String.isBlank(rawAgentResponse)) {
            return '';
        }

        try {
            return extractMessageFromPayload(JSON.deserializeUntyped(rawAgentResponse));
        } catch (Exception ignored) {
            // Plain-text or non-JSON agent responses should flow through unchanged.
        }

        return rawAgentResponse;
    }

    @TestVisible
    private static String extractMessageFromPayload(Object parsedPayload) {
        if (parsedPayload == null) {
            return '';
        }

        if (parsedPayload instanceof String) {
            String nestedPayload = String.valueOf(parsedPayload);
            if (String.isBlank(nestedPayload)) {
                return '';
            }

            try {
                return extractMessageFromPayload(JSON.deserializeUntyped(nestedPayload));
            } catch (Exception ignored) {
                return nestedPayload;
            }
        }

        if (parsedPayload instanceof Map<String, Object>) {
            Map<String, Object> payloadMap = (Map<String, Object>) parsedPayload;

            if (payloadMap.containsKey('value')) {
                Object valuePayload = payloadMap.get('value');
                if (valuePayload instanceof String) {
                    return String.valueOf(valuePayload);
                }

                if (valuePayload instanceof Map<String, Object>) {
                    Map<String, Object> valueMap = (Map<String, Object>) valuePayload;
                    if (valueMap.containsKey('message')) {
                        return String.valueOf(valueMap.get('message'));
                    }
                }
            }

            if (payloadMap.containsKey('message')) {
                return String.valueOf(payloadMap.get('message'));
            }
        }

        return String.valueOf(parsedPayload);
    }

    @TestVisible
    private static String normalizeAgentErrorMessage(
        String rawErrorMessage,
        String resolvedAgentApiName,
        String resolvedAgentActionVersion
    ) {
        String trimmedMessage = rawErrorMessage == null ? '' : rawErrorMessage.trim();
        if (String.isBlank(trimmedMessage)) {
            return 'The care assistant could not respond right now. Please try again.';
        }

        if (
            trimmedMessage.contains('Agent configuration data not found for actionName')
            || trimmedMessage.contains('MISSING_RECORD')
        ) {
            return AGENT_SETUP_MESSAGE
                + ' Agent API name: ' + resolvedAgentApiName
                + '. Action version: ' + resolvedAgentActionVersion + '.';
        }

        if (
            trimmedMessage.contains('UNKNOWN_EXCEPTION')
            && trimmedMessage.contains('Something went wrong. Try again later.')
        ) {
            return 'Care concierge reached Agentforce, but the published agent returned a platform error. '
                + 'Please try again. If it keeps happening, re-open the active agent version in Agent Builder and publish it again.';
        }

        return trimmedMessage;
    }

    public virtual class AgentGateway {
        public virtual void validate(String agentApiName, String agentActionVersion) {
            Invocable.Action.createCustomAction(
                'generateAiAgentResponse',
                null,
                agentApiName,
                agentActionVersion
            );
        }

        public virtual AgentInvocationResult invoke(
            String userMessage,
            String sessionId,
            String agentApiName,
            String agentActionVersion
        ) {
            Invocable.Action action = Invocable.Action.createCustomAction(
                'generateAiAgentResponse',
                null,
                agentApiName,
                agentActionVersion
            );

            action.setInvocationParameter('userMessage', userMessage);

            if (String.isNotBlank(sessionId)) {
                action.setInvocationParameter('sessionId', sessionId);
            }

            List<Invocable.Action.Result> results = action.invoke();
            if (results.isEmpty()) {
                return createFailureResult(
                    'The care assistant did not return a result.'
                );
            }

            Invocable.Action.Result actionResult = results[0];
            if (!actionResult.isSuccess()) {
                return createFailureResult(
                    normalizeAgentErrorMessage(
                        'The care assistant could not complete the request: '
                        + String.valueOf(actionResult.getErrors()),
                        agentApiName,
                        agentActionVersion
                    )
                );
            }

            Map<String, Object> outputParameters = actionResult.getOutputParameters();
            Object rawAgentResponsePayload =
                outputParameters != null && outputParameters.containsKey('agentResponse')
                    ? outputParameters.get('agentResponse')
                    : null;
            String rawAgentResponse =
                rawAgentResponsePayload instanceof String
                    ? String.valueOf(rawAgentResponsePayload)
                    : rawAgentResponsePayload != null
                        ? JSON.serialize(rawAgentResponsePayload)
                        : null;
            String nextSessionId =
                outputParameters != null && outputParameters.containsKey('sessionId')
                    ? String.valueOf(outputParameters.get('sessionId'))
                    : sessionId;

            return createSuccessResult(rawAgentResponse, nextSessionId);
        }
    }

    @TestVisible
    private static AgentInvocationResult createSuccessResult(
        String rawAgentResponse,
        String sessionId
    ) {
        AgentInvocationResult result = new AgentInvocationResult();
        result.success = true;
        result.rawAgentResponse = rawAgentResponse;
        result.sessionId = sessionId;
        return result;
    }

    @TestVisible
    private static AgentInvocationResult createFailureResult(String errorMessage) {
        AgentInvocationResult result = new AgentInvocationResult();
        result.success = false;
        result.errorMessage = errorMessage;
        return result;
    }
}
