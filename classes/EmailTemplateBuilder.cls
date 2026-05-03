public class EmailTemplateBuilder {

    public static String formatDateTime(Datetime dt) {
        if (dt == null) return '';
        return dt.format('dd MMM yyyy, hh:mm a');
    }

    // ❌ CANCEL EMAIL
    public static String buildCancelEmail(String doctor, String hospital, Datetime Aptime) {

        return '<html><body>' +
            '<p>Dear Patient,</p>' +

            '<p>Your appointment has been <b style="color:red;">CANCELED</b>.</p>' +

            '<p>' +
            '<b>Doctor:</b> ' + doctor + '<br/>' +
            '<b>Hospital:</b> ' + hospital + '<br/>' +
            '<b>Scheduled Time:</b> ' + formatDateTime(Aptime) +
            '</p>' +

            '<p>If you need assistance, please contact us.</p>' +

            '<br/><br/>' +
            '<p>Thanks and Regards,<br/>' +
            '<b>Onco Health Care</b></p>' +

            '</body></html>';
    }

    // 🔁 RESCHEDULE EMAIL
    public static String buildRescheduleEmail(String doctor, String hospital, Datetime oldTime, Datetime newTime) {

        return '<html><body>' +
            '<p>Dear Patient,</p>' +

            '<p>Your appointment has been <b style="color:orange;">RESCHEDULED</b>.</p>' +

            '<p>' +
            '<b>Doctor:</b> ' + doctor + '<br/>' +
            '<b>Hospital:</b> ' + hospital +
            '</p>' +

            '<p>' +
            '<b>Previous Time:</b> ' + formatDateTime(oldTime) + '<br/>' +
            '<b>New Time:</b> ' + formatDateTime(newTime) +
            '</p>' +

            '<p>Please note the updated schedule.</p>' +

            '<br/><br/>' +
            '<p>Thanks and Regards,<br/>' +
            '<b>Onco Health Care</b></p>' +

            '</body></html>';
    }
}