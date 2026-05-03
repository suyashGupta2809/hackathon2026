/**
 * Reusable appointment notification copy for email, SMS, and WhatsApp.
 *
 * Example:
 * AppointmentNotificationTemplates.TemplateBundle templateBundle =
 *     AppointmentNotificationTemplates.getTemplate(
 *         AppointmentNotificationTemplates.EVENT_CONFIRMATION
 *     );
 * AppointmentNotificationTemplates.TemplateBundle renderedBundle =
 *     AppointmentNotificationTemplates.renderBundle(
 *         templateBundle,
 *         new Map<String, String>{
 *             'patientName' => 'Aarav Singh',
 *             'appointmentNumber' => 'APT-10021',
 *             'appointmentDate' => '12 May 2026',
 *             'appointmentTime' => '09:00 AM',
 *             'doctorName' => 'Dr. Meera Sharma',
 *             'facilityName' => 'Apollo Hospital',
 *             'organizationName' => 'Onco Care',
 *             'supportPhone' => '+91 1800 123 4567'
 *         }
 *     );
 */
public with sharing class AppointmentNotificationTemplates {
    public static final String EVENT_CONFIRMATION = 'confirmation';
    public static final String EVENT_CANCELLATION = 'cancellation';
    public static final String EVENT_RESCHEDULE = 'reschedule';

    public class UnsupportedTemplateException extends Exception {}

    public class MessageTemplate {
        public String subject;
        public String body;

        public MessageTemplate(String subjectValue, String bodyValue) {
            subject = subjectValue;
            body = bodyValue;
        }
    }

    public class TemplateBundle {
        public String eventType;
        public MessageTemplate email;
        public MessageTemplate sms;
        public MessageTemplate whatsapp;
        public List<String> supportedTokens;

        public TemplateBundle(
            String eventTypeValue,
            MessageTemplate emailValue,
            MessageTemplate smsValue,
            MessageTemplate whatsappValue
        ) {
            eventType = eventTypeValue;
            email = emailValue;
            sms = smsValue;
            whatsapp = whatsappValue;
            supportedTokens = getSupportedTokens();
        }
    }

    public static TemplateBundle getTemplate(String eventType) {
        String normalisedEvent = String.isBlank(eventType)
            ? null
            : eventType.trim().toLowerCase();

        if (normalisedEvent == EVENT_CONFIRMATION) {
            return getConfirmationTemplate();
        }
        if (normalisedEvent == EVENT_CANCELLATION) {
            return getCancellationTemplate();
        }
        if (normalisedEvent == EVENT_RESCHEDULE) {
            return getRescheduleTemplate();
        }

        throw new UnsupportedTemplateException(
            'Unsupported appointment notification event: ' + eventType
        );
    }

    public static TemplateBundle getConfirmationTemplate() {
        return new TemplateBundle(
            EVENT_CONFIRMATION,
            new MessageTemplate(
                'Appointment confirmed: {{appointmentDate}} at {{appointmentTime}}',
                joinLines(
                    new List<String>{
                        'Dear {{patientName}},',
                        '',
                        'Your appointment has been confirmed.',
                        '',
                        'Appointment number: {{appointmentNumber}}',
                        'Date: {{appointmentDate}}',
                        'Time: {{appointmentTime}}',
                        'Doctor: {{doctorName}}',
                        'Facility: {{facilityName}}',
                        '',
                        'If you need to change this appointment, please call {{supportPhone}}.',
                        '',
                        'Regards,',
                        '{{organizationName}}'
                    }
                )
            ),
            new MessageTemplate(
                null,
                '{{organizationName}}: Appointment confirmed for {{patientName}} on {{appointmentDate}} at {{appointmentTime}} with {{doctorName}} at {{facilityName}}. Ref {{appointmentNumber}}. Call {{supportPhone}} if you need help.'
            ),
            new MessageTemplate(
                null,
                joinLines(
                    new List<String>{
                        'Hello {{patientName}},',
                        '',
                        'Your appointment is confirmed.',
                        'Date: {{appointmentDate}}',
                        'Time: {{appointmentTime}}',
                        'Doctor: {{doctorName}}',
                        'Facility: {{facilityName}}',
                        'Reference: {{appointmentNumber}}',
                        '',
                        'Need any help? Call {{supportPhone}}.',
                        '',
                        '{{organizationName}}'
                    }
                )
            )
        );
    }

    public static TemplateBundle getCancellationTemplate() {
        return new TemplateBundle(
            EVENT_CANCELLATION,
            new MessageTemplate(
                'Appointment cancelled: {{appointmentDate}} at {{appointmentTime}}',
                joinLines(
                    new List<String>{
                        'Dear {{patientName}},',
                        '',
                        'Your appointment scheduled for {{appointmentDate}} at {{appointmentTime}} has been cancelled.',
                        '',
                        'Doctor: {{doctorName}}',
                        'Facility: {{facilityName}}',
                        'Reference: {{appointmentNumber}}',
                        '',
                        'If you did not request this cancellation or still need support, please call {{supportPhone}}.',
                        '',
                        'Regards,',
                        '{{organizationName}}'
                    }
                )
            ),
            new MessageTemplate(
                null,
                '{{organizationName}}: Your appointment on {{appointmentDate}} at {{appointmentTime}} with {{doctorName}} has been cancelled. Ref {{appointmentNumber}}. Call {{supportPhone}} if you need support.'
            ),
            new MessageTemplate(
                null,
                joinLines(
                    new List<String>{
                        'Hello {{patientName}},',
                        '',
                        'Your appointment has been cancelled.',
                        'Date: {{appointmentDate}}',
                        'Time: {{appointmentTime}}',
                        'Doctor: {{doctorName}}',
                        'Facility: {{facilityName}}',
                        'Reference: {{appointmentNumber}}',
                        '',
                        'If you still need assistance, call {{supportPhone}}.',
                        '',
                        '{{organizationName}}'
                    }
                )
            )
        );
    }

    public static TemplateBundle getRescheduleTemplate() {
        return new TemplateBundle(
            EVENT_RESCHEDULE,
            new MessageTemplate(
                'Appointment rescheduled: {{appointmentDate}} at {{appointmentTime}}',
                joinLines(
                    new List<String>{
                        'Dear {{patientName}},',
                        '',
                        'Your appointment has been rescheduled.',
                        '',
                        'Previous slot: {{previousAppointmentDate}} at {{previousAppointmentTime}}',
                        'New slot: {{appointmentDate}} at {{appointmentTime}}',
                        'Doctor: {{doctorName}}',
                        'Facility: {{facilityName}}',
                        'Reference: {{appointmentNumber}}',
                        '',
                        'If this new time does not work for you, please call {{supportPhone}}.',
                        '',
                        'Regards,',
                        '{{organizationName}}'
                    }
                )
            ),
            new MessageTemplate(
                null,
                '{{organizationName}}: Your appointment has moved from {{previousAppointmentDate}} {{previousAppointmentTime}} to {{appointmentDate}} {{appointmentTime}} with {{doctorName}} at {{facilityName}}. Ref {{appointmentNumber}}. Call {{supportPhone}} if needed.'
            ),
            new MessageTemplate(
                null,
                joinLines(
                    new List<String>{
                        'Hello {{patientName}},',
                        '',
                        'Your appointment has been rescheduled.',
                        'Previous slot: {{previousAppointmentDate}} at {{previousAppointmentTime}}',
                        'New slot: {{appointmentDate}} at {{appointmentTime}}',
                        'Doctor: {{doctorName}}',
                        'Facility: {{facilityName}}',
                        'Reference: {{appointmentNumber}}',
                        '',
                        'If you want another slot, call {{supportPhone}}.',
                        '',
                        '{{organizationName}}'
                    }
                )
            )
        );
    }

    public static TemplateBundle renderBundle(
        TemplateBundle sourceTemplate,
        Map<String, String> mergeValues
    ) {
        if (sourceTemplate == null) {
            return null;
        }

        return new TemplateBundle(
            sourceTemplate.eventType,
            renderMessage(sourceTemplate.email, mergeValues),
            renderMessage(sourceTemplate.sms, mergeValues),
            renderMessage(sourceTemplate.whatsapp, mergeValues)
        );
    }

    public static String renderText(String sourceText, Map<String, String> mergeValues) {
        if (sourceText == null) {
            return null;
        }

        Map<String, String> safeMergeValues = mergeValues == null
            ? new Map<String, String>()
            : mergeValues;
        String renderedText = sourceText;

        for (String tokenName : getSupportedTokens()) {
            String replacementValue = safeMergeValues.containsKey(tokenName)
                ? safeMergeValues.get(tokenName)
                : '';
            renderedText = renderedText.replace(
                '{{' + tokenName + '}}',
                replacementValue == null ? '' : replacementValue
            );
        }

        return renderedText;
    }

    public static List<String> getSupportedTokens() {
        return new List<String>{
            'patientName',
            'appointmentNumber',
            'appointmentDate',
            'appointmentTime',
            'doctorName',
            'facilityName',
            'organizationName',
            'supportPhone',
            'previousAppointmentDate',
            'previousAppointmentTime'
        };
    }

    private static MessageTemplate renderMessage(
        MessageTemplate sourceMessage,
        Map<String, String> mergeValues
    ) {
        if (sourceMessage == null) {
            return null;
        }

        return new MessageTemplate(
            renderText(sourceMessage.subject, mergeValues),
            renderText(sourceMessage.body, mergeValues)
        );
    }

    private static String joinLines(List<String> lines) {
        return String.join(lines, '\n');
    }
}