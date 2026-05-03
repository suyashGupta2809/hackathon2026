@isTest
private class AppointmentNotificationTemplatesTest {

    @isTest
    static void testGetTemplateReturnsConfirmationBundle() {
        AppointmentNotificationTemplates.TemplateBundle templateBundle =
            AppointmentNotificationTemplates.getTemplate(
                AppointmentNotificationTemplates.EVENT_CONFIRMATION
            );

        System.assertEquals(
            AppointmentNotificationTemplates.EVENT_CONFIRMATION,
            templateBundle.eventType
        );
        System.assertNotEquals(null, templateBundle.email);
        System.assertNotEquals(null, templateBundle.sms);
        System.assertNotEquals(null, templateBundle.whatsapp);
        System.assert(
            templateBundle.email.subject.contains('{{appointmentDate}}'),
            'The confirmation email subject should keep merge tokens for batch rendering.'
        );
        System.assert(
            templateBundle.supportedTokens.contains('patientName'),
            'The template bundle should publish supported merge tokens.'
        );
    }

    @isTest
    static void testRenderBundleReplacesConfirmationTokens() {
        AppointmentNotificationTemplates.TemplateBundle renderedBundle =
            AppointmentNotificationTemplates.renderBundle(
                AppointmentNotificationTemplates.getConfirmationTemplate(),
                buildMergeValues()
            );

        System.assertEquals(
            'Appointment confirmed: 12 May 2026 at 09:00 AM',
            renderedBundle.email.subject
        );
        System.assert(
            renderedBundle.email.body.contains('Dear Aarav Singh,'),
            'The email body should render the patient name.'
        );
        System.assert(
            renderedBundle.sms.body.contains('Ref APT-10021'),
            'The SMS body should render the appointment reference.'
        );
        System.assert(
            renderedBundle.whatsapp.body.contains('Apollo Hospital'),
            'The WhatsApp body should render the facility name.'
        );
    }

    @isTest
    static void testRenderBundleReplacesRescheduleTokens() {
        AppointmentNotificationTemplates.TemplateBundle renderedBundle =
            AppointmentNotificationTemplates.renderBundle(
                AppointmentNotificationTemplates.getRescheduleTemplate(),
                buildMergeValues()
            );

        System.assert(
            renderedBundle.email.body.contains(
                'Previous slot: 10 May 2026 at 03:00 PM'
            ),
            'The reschedule email should include the previous slot.'
        );
        System.assert(
            renderedBundle.email.body.contains(
                'New slot: 12 May 2026 at 09:00 AM'
            ),
            'The reschedule email should include the new slot.'
        );
        System.assert(
            renderedBundle.sms.body.contains('Dr. Meera Sharma'),
            'The reschedule SMS should render the doctor name.'
        );
    }

    @isTest
    static void testRenderTextBlanksMissingSupportedTokens() {
        String renderedText = AppointmentNotificationTemplates.renderText(
            'Hello {{patientName}}. Call {{supportPhone}}.',
            new Map<String, String>{
                'patientName' => 'Aarav Singh'
            }
        );

        System.assertEquals('Hello Aarav Singh. Call .', renderedText);
    }

    @isTest
    static void testGetTemplateThrowsForUnsupportedEvent() {
        try {
            AppointmentNotificationTemplates.getTemplate('followup');
            System.assert(false, 'An unsupported event should throw an exception.');
        } catch (AppointmentNotificationTemplates.UnsupportedTemplateException ex) {
            System.assert(
                ex.getMessage().contains('Unsupported appointment notification event'),
                'The exception should explain why the template was rejected.'
            );
        }
    }

    private static Map<String, String> buildMergeValues() {
        return new Map<String, String>{
            'patientName' => 'Aarav Singh',
            'appointmentNumber' => 'APT-10021',
            'appointmentDate' => '12 May 2026',
            'appointmentTime' => '09:00 AM',
            'doctorName' => 'Dr. Meera Sharma',
            'facilityName' => 'Apollo Hospital',
            'organizationName' => 'Onco Care',
            'supportPhone' => '+91 1800 123 4567',
            'previousAppointmentDate' => '10 May 2026',
            'previousAppointmentTime' => '03:00 PM'
        };
    }
}