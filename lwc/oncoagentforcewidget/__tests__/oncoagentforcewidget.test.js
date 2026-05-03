import { createElement } from '@lwc/engine-dom';
import OncoAgentforceWidget from 'c/oncoagentforcewidget';
import sendMessage from '@salesforce/apex/OncoAgentforceController.sendMessage';

jest.mock(
    '@salesforce/apex/OncoAgentforceController.sendMessage',
    () => ({
        default: jest.fn()
    }),
    { virtual: true }
);

const flushPromises = async () => {
    await Promise.resolve();
    await Promise.resolve();
};

describe('c-oncoagentforcewidget', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }

        jest.clearAllMocks();
    });

    it('shows a disabled notice when agentforce is turned off', async () => {
        const element = createElement('c-oncoagentforcewidget', {
            is: OncoAgentforceWidget
        });
        element.agentforceEnabled = false;

        document.body.appendChild(element);
        await flushPromises();

        expect(element.shadowRoot.querySelector('.message-info').textContent).toContain(
            'Agentforce chat is currently disabled'
        );
    });

    it('sends the prompt through Apex and renders the assistant reply', async () => {
        sendMessage.mockResolvedValue({
            success: true,
            sessionId: 'session-123',
            agentMessage: 'I can help you book that appointment.',
            rawAgentResponse: '{"type":"Text","value":"I can help you book that appointment."}'
        });

        const element = createElement('c-oncoagentforcewidget', {
            is: OncoAgentforceWidget
        });
        element.accountId = '001000000000001AAA';

        document.body.appendChild(element);
        await flushPromises();

        const input = element.shadowRoot.querySelector('.composer-input');
        input.value = 'Need help with my next appointment';
        input.dispatchEvent(new CustomEvent('input'));

        element.shadowRoot.querySelector('.composer-submit').click();
        await flushPromises();

        expect(sendMessage).toHaveBeenCalledWith({
            userMessage: 'Need help with my next appointment',
            sessionId: '',
            agentApiName: 'Health_Care_Support',
            agentActionVersion: '1.0.0',
            patientAccountId: '001000000000001AAA'
        });

        const messageTexts = Array.from(
            element.shadowRoot.querySelectorAll('.message-text')
        ).map((node) => node.textContent);

        expect(messageTexts).toContain('Need help with my next appointment');
        expect(messageTexts).toContain('I can help you book that appointment.');
    });

    it('resets the transcript back to the welcome state', async () => {
        sendMessage.mockResolvedValue({
            success: true,
            sessionId: 'session-123',
            agentMessage: 'Here is your care plan summary.'
        });

        const element = createElement('c-oncoagentforcewidget', {
            is: OncoAgentforceWidget
        });

        document.body.appendChild(element);
        await flushPromises();

        const input = element.shadowRoot.querySelector('.composer-input');
        input.value = 'Review my care plan';
        input.dispatchEvent(new CustomEvent('input'));

        element.shadowRoot.querySelector('.composer-submit').click();
        await flushPromises();

        element.shadowRoot.querySelector('.conversation-reset').click();
        await flushPromises();

        const messageTexts = Array.from(
            element.shadowRoot.querySelectorAll('.message-text')
        ).map((node) => node.textContent);

        expect(messageTexts).toEqual([
            'I can help with appointments, care plans, lab updates, and next steps. Send a message below to start the conversation.'
        ]);
    });

    it('dispatches an appointment change event for appointment-related agent responses', async () => {
        sendMessage.mockResolvedValue({
            success: true,
            sessionId: 'session-123',
            agentMessage: 'Appointment booked successfully.',
            rawAgentResponse: '{"type":"Text","value":"Appointment booked successfully."}'
        });

        const element = createElement('c-oncoagentforcewidget', {
            is: OncoAgentforceWidget
        });

        const handler = jest.fn();
        element.addEventListener('agentappointmentchange', handler);

        document.body.appendChild(element);
        await flushPromises();

        const input = element.shadowRoot.querySelector('.composer-input');
        input.value = 'Book appointment with Dr Rao';
        input.dispatchEvent(new CustomEvent('input'));

        element.shadowRoot.querySelector('.composer-submit').click();
        await flushPromises();

        expect(handler).toHaveBeenCalledTimes(1);
    });
});
