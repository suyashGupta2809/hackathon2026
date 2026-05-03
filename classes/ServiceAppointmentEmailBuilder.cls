/**
 * @description Builds HTML email bodies for Service Appointment notifications.
 */
public with sharing class ServiceAppointmentEmailBuilder {

    /**
     * @description Builds the canceled appointment email body.
     * @param doctorName The doctor's full name.
     * @param hospitalName The hospital name.
     * @param scheduledStart The new scheduled start time.
     * @return HTML email body.
     */
    public static String buildCanceledBody(String doctorName, String hospitalName, Datetime scheduledStart) {
        List<String> lines = new List<String>();
        lines.add('Hello,');
        lines.add('Your appointment has been canceled.');
        lines.add('Scheduled start: ' + formatDateTime(scheduledStart));
        lines.add('Doctor: ' + safeValue(doctorName));
        lines.add('Hospital: ' + safeValue(hospitalName));
        return toHtml(lines);
    }

    /**
     * @description Builds the rescheduled appointment email body.
     * @param doctorName The doctor's full name.
     * @param hospitalName The hospital name.
     * @param oldStart The old scheduled start time.
     * @param newStart The new scheduled start time.
     * @return HTML email body.
     */
    public static String buildRescheduledBody(String doctorName, String hospitalName, Datetime oldStart, Datetime newStart) {
        List<String> lines = new List<String>();
        lines.add('Hello,');
        lines.add('Your appointment has been rescheduled.');
        lines.add('Previous start: ' + formatDateTime(oldStart));
        lines.add('New start: ' + formatDateTime(newStart));
        lines.add('Doctor: ' + safeValue(doctorName));
        lines.add('Hospital: ' + safeValue(hospitalName));
        return toHtml(lines);
    }

    private static String toHtml(List<String> lines) {
        String body = '<html><body>';
        for (String line : lines) {
            body += '<p>' + EncodingUtil.urlDecode(EncodingUtil.urlEncode(line, 'UTF-8'), 'UTF-8') + '</p>';
        }
        body += '<p>Thanks and Regards<br/>Onco Health Care</p>';
        body += '</body></html>';
        return body;
    }

    private static String formatDateTime(Datetime value) {
        return value == null ? 'N/A' : String.valueOf(value);
    }

    private static String safeValue(String value) {
        return String.isBlank(value) ? 'N/A' : value;
    }
}