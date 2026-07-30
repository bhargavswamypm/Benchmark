/**
 * Lightweight parsed representation of a Zoho Books invoice response.
 */
public class ZohoInvoiceWrapper {

    public String invoiceId;
    public String invoiceNumber;
    public String status;      // draft, sent, viewed, overdue, paid, void, partially_paid
    public Decimal total;
    public Decimal balance;
    public Decimal amountPaid;
    public String Oppname;
    public List<ZohoPaymentWrapper> payments;

    public static ZohoInvoiceWrapper fromMap(Map<String, Object> invoiceMap) {

        if (invoiceMap == null) {
            return null;
        }

        ZohoInvoiceWrapper w = new ZohoInvoiceWrapper();

        w.invoiceId     = (String) invoiceMap.get('invoice_id');
        w.invoiceNumber = (String) invoiceMap.get('invoice_number');
        w.status        = (String) invoiceMap.get('status');
        w.total         = toDecimal(invoiceMap.get('total'));
        w.balance       = toDecimal(invoiceMap.get('balance'));
        w.Oppname       = (String) invoiceMap.get('cf_opportunity_name');
        w.amountPaid    = (w.total - w.balance).setScale(2);

        w.payments = new List<ZohoPaymentWrapper>();

        Object paymentsRaw = invoiceMap.get('payments');

        if (paymentsRaw instanceof List<Object>) {

            for (Object paymentObj : (List<Object>) paymentsRaw) {

                w.payments.add(
                    ZohoPaymentWrapper.fromMap(
                        (Map<String, Object>) paymentObj
                    )
                );
            }
        }

        return w;
    }

    private static Decimal toDecimal(Object value) {

        if (value == null) {
            return 0;
        }

        return Decimal.valueOf(String.valueOf(value));
    }
}