import { LightningElement, api } from 'lwc';
import sendMessage from '@salesforce/apex/OncoAgentforceController.sendMessage';
import getAgentAvailability from '@salesforce/apex/OncoAgentforceController.getAgentAvailability';

const DEFAULT_PROMPTS = [
    { id: 'appointments', label: 'Book appointment' }
   /* { id: 'oncologist', label: 'Find oncologist' },
    { id: 'careplan', label: 'Review my care plan' },
    { id: 'labs', label: 'Check lab results' }*/
];

const DEFAULT_AGENT_API_NAME = 'Health_Care_Support';
const DEFAULT_AGENT_ACTION_VERSION = '1.0.0';
const DEFAULT_WELCOME_MESSAGE =
    'I can help with appointments, care plans, lab updates, and next steps. Send a message below to start the conversation.';

export default class OncoAgentforceWidget extends LightningElement {
    @api agentforceEnabled;
    @api embeddedServiceUrl = '';
    @api embeddedServiceName = '';
    @api embeddedServiceId = '';
    @api embeddedServiceSiteUrl = '';
    @api orgId = '';
    @api accountId = '';
    @api contactId = '';
    @api accountFieldName = '';
    @api agentApiName = DEFAULT_AGENT_API_NAME;
    @api agentActionVersion = DEFAULT_AGENT_ACTION_VERSION;

    inputValue = '';
    messages = [];
    isSending = false;
    hasError = false;
    errorMessage = '';
    sessionId = '';
    isCheckingAvailability = false;
    isAgentConfigured = true;
    agentAvailabilityMessage = '';

    prompts = DEFAULT_PROMPTS;

    _messageSequence = 0;
    _scrollPending = false;

    connectedCallback() {
        this.resetConversationState();
        this.loadAgentAvailability();
    }

    renderedCallback() {
        if (!this._scrollPending) {
            return;
        }

        this._scrollPending = false;
        const thread = this.template.querySelector('[data-message-list]');
        if (thread) {
            thread.scrollTop = thread.scrollHeight;
        }
    }

    get widgetClass() {
        return 'widget-shell';
    }

    get statusClass() {
        if (!this.isAgentforceEnabled) {
            return 'status-pill status-offline';
        }

        if (this.hasAgentConfigurationIssue) {
            return 'status-pill status-warning';
        }

        if (this.hasError) {
            return 'status-pill status-error';
        }

        if (this.isSending) {
            return 'status-pill status-connecting';
        }

        return 'status-pill status-live';
    }

    get statusLabel() {
        if (!this.isAgentforceEnabled) {
            return 'Offline';
        }

        if (this.hasAgentConfigurationIssue) {
            return 'Needs setup';
        }

        if (this.hasError) {
            return 'Needs attention';
        }

        if (this.isSending) {
            return 'Responding';
        }

        return 'Ready';
    }

    get heroButtonLabel() {
        return this.hasConversation ? 'Start fresh' : 'New thread';
    }

    get composerButtonLabel() {
        return this.isSending ? 'Sending...' : 'Send';
    }

    get isAgentforceEnabled() {
        return this.agentforceEnabled !== false && this.agentforceEnabled !== 'false';
    }

    get isComposerDisabled() {
        return !this.isAgentforceEnabled
            || this.isSending
            || this.isCheckingAvailability
            || this.hasAgentConfigurationIssue;
    }

    get hasConversation() {
        return this.messages.length > 1 || Boolean(this.sessionId);
    }

    get showDisabledNotice() {
        return !this.isAgentforceEnabled;
    }

    get showConfigurationNotice() {
        return this.hasAgentConfigurationIssue && Boolean(this.agentAvailabilityMessage);
    }

    get showErrorBanner() {
        return this.hasError && Boolean(this.errorMessage);
    }

    get showResetButton() {
        return this.hasConversation;
    }

    get showTypingIndicator() {
        return this.isSending;
    }

    get showStarterPrompts() {
        return !this.hasConversation && this.prompts.length > 0 && !this.hasAgentConfigurationIssue;
    }

    get composerPlaceholder() {
        if (this.hasAgentConfigurationIssue) {
            return 'Care concierge needs Agentforce setup before chat can start.';
        }

        if (this.isCheckingAvailability) {
            return 'Checking care concierge availability...';
        }

        return this.hasConversation
            ? 'Reply to Care Concierge...'
            : 'Type your first message to Care Concierge...';
    }

    get resolvedAgentApiName() {
        return this.agentApiName || DEFAULT_AGENT_API_NAME;
    }

    get resolvedAgentActionVersion() {
        return this.agentActionVersion || DEFAULT_AGENT_ACTION_VERSION;
    }

    get hasAgentConfigurationIssue() {
        return !this.isAgentConfigured;
    }

    async loadAgentAvailability() {
        if (!this.isAgentforceEnabled) {
            this.isAgentConfigured = false;
            this.agentAvailabilityMessage = '';
            return;
        }

        this.isCheckingAvailability = true;

        try {
            const availability = await getAgentAvailability({
                agentApiName: this.resolvedAgentApiName
            });

            this.isAgentConfigured = availability?.available !== false;
            this.agentAvailabilityMessage = availability?.message || '';
        } catch (error) {
            this.isAgentConfigured = false;
            this.agentAvailabilityMessage = this.reduceError(error);
        } finally {
            this.isCheckingAvailability = false;
        }
    }

    handleInput(event) {
        this.inputValue = event.target.value;
        if (this.hasError) {
            this.hasError = false;
            this.errorMessage = '';
        }
    }

    handleKey(event) {
        if (event.key === 'Enter' && !event.shiftKey) {
            event.preventDefault();
            this.handleSend();
        }
    }

    handleSend() {
        this.submitPrompt(this.inputValue);
    }

    handlePrompt(event) {
        this.submitPrompt(event.currentTarget.dataset.prompt);
    }

    handleStartFresh() {
        this.resetConversationState();
    }

    handleResetChat() {
        this.resetConversationState();
    }

    @api
    async submitSuggestedPrompt(prompt) {
        await this.submitPrompt(prompt);
    }

    async submitPrompt(rawPrompt) {
        if (!this.isAgentforceEnabled) {
            return;
        }

        if (this.hasAgentConfigurationIssue) {
            this.hasError = true;
            this.errorMessage =
                this.agentAvailabilityMessage
                || 'Care concierge is not ready in this org yet. Please use manual booking for now.';
            return;
        }

        const prompt = (rawPrompt || '').trim();
        if (!prompt || this.isComposerDisabled) {
            return;
        }

        this.hasError = false;
        this.errorMessage = '';
        this.inputValue = '';
        this.isSending = true;
        this.appendMessage('user', prompt);

        try {
            const response = await sendMessage({
                userMessage: prompt,
                sessionId: this.sessionId,
                agentApiName: this.resolvedAgentApiName,
                agentActionVersion: this.resolvedAgentActionVersion,
                patientAccountId: this.accountId || ''
            });

            if (response?.success) {
                this.sessionId = response.sessionId || this.sessionId;
                this.appendMessage(
                    'assistant',
                    response.agentMessage ||
                        'The care assistant completed the request but did not return any text.'
                );
                this.notifyAppointmentChange(prompt, response);
                return;
            }

            this.showAgentFailure(
                response?.errorMessage ||
                    'The care assistant could not respond right now. Please try again.'
            );
        } catch (error) {
            this.showAgentFailure(this.reduceError(error));
        } finally {
            this.isSending = false;
        }
    }

    showAgentFailure(message) {
        this.hasError = true;
        this.errorMessage = message;
        this.appendMessage('assistant', message, { isError: true });
    }

    notifyAppointmentChange(prompt, response) {
        const combinedText = [
            prompt,
            response?.agentMessage,
            response?.rawAgentResponse
        ]
            .filter(Boolean)
            .join(' ')
            .toLowerCase();

        if (
            !/appointment|booked|scheduled|rescheduled|cancelled|canceled/.test(
                combinedText
            )
        ) {
            return;
        }

        this.dispatchEvent(
            new CustomEvent('agentappointmentchange', {
                bubbles: true,
                composed: true,
                detail: {
                    sessionId: this.sessionId,
                    agentMessage: response?.agentMessage || '',
                    rawAgentResponse: response?.rawAgentResponse || ''
                }
            })
        );
    }

    resetConversationState() {
        this.inputValue = '';
        this.sessionId = '';
        this.isSending = false;
        this.hasError = false;
        this.errorMessage = '';
        this._messageSequence = 0;
        this.messages = [
            this.buildMessage('assistant', DEFAULT_WELCOME_MESSAGE, {
                metaLabel: 'Care concierge'
            })
        ];
        this.queueScroll();
    }

    appendMessage(role, text, options = {}) {
        this.messages = [...this.messages, this.buildMessage(role, text, options)];
        this.queueScroll();
    }

    buildMessage(role, text, { isError = false, metaLabel } = {}) {
        const isAssistant = role === 'assistant';
        const isUser = role === 'user';
        const timestamp = metaLabel || this.formatTimestamp();

        return {
            id: `message-${++this._messageSequence}`,
            role,
            text,
            metaLabel: timestamp,
            rowClass: `message-row ${isUser ? 'message-row-user' : 'message-row-assistant'}`,
            bubbleClass: [
                'message-bubble',
                isUser ? 'message-bubble-user' : 'message-bubble-assistant',
                isError ? 'message-bubble-error' : ''
            ]
                .filter(Boolean)
                .join(' '),
            isAssistant,
            isUser
        };
    }

    queueScroll() {
        this._scrollPending = true;
    }

    formatTimestamp() {
        return new Date().toLocaleTimeString('en-US', {
            hour: 'numeric',
            minute: '2-digit'
        });
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body
                .map((entry) => entry?.message)
                .filter(Boolean)
                .join(', ');
        }

        return (
            error?.body?.message ||
            error?.message ||
            'We could not reach the care assistant right now. Please try again.'
        );
    }
}
