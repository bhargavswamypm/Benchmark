/**
 * Wrapper for payment information returned by Zoho Books.
 */
public class ZohoPaymentWrapper {

    public String paymentId;
    public Decimal amount;
    public String paymentDate;
    public String paymentMode;

    public static ZohoPaymentWrapper fromMap(Map<String, Object> paymentMap) {

        ZohoPaymentWrapper p = new ZohoPaymentWrapper();

        p.paymentId = (String) paymentMap.get('payment_id');
        p.amount = toDecimal(paymentMap.get('amount'));
        p.paymentDate = (String) paymentMap.get('date');
        p.paymentMode = (String) paymentMap.get('payment_mode');

        return p;
    }

    private static Decimal toDecimal(Object value) {

        if (value == null) {
            return 0;
        }

        return Decimal.valueOf(String.valueOf(value));
    }
}