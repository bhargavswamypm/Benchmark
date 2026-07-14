/**
 * Author: Bhargav
 * Purpose: Invocable Apex class that allows Salesforce Flow to send WhatsApp template messages.
 * Accepts message details from Flow and triggers asynchronous processing using Queueable Apex.
 */
public class WhatsAppFlowSender {

    public class FlowInput {
        @InvocableVariable(label='Record Id' required=true)
        public String recordId;

        @InvocableVariable(label='Phone Number' required=true)
        public String phoneNumber;

        @InvocableVariable(label='Template Name' required=true)
        public String templateName;

        @InvocableVariable(label='Customer Name' required=false)
        public String customerName;

        @InvocableVariable(label='Variable 1' required=false)
        public String variable1;

        @InvocableVariable(label='Variable 2' required=false)
        public String variable2;

        @InvocableVariable(label='Variable 3' required=false)
        public String variable3;

        @InvocableVariable(label='Object Type' required=false)
        public String objectType;
    }

    @InvocableMethod(
        label='Send WhatsApp Template Message'
        description='Sends a WhatsApp template message from Flow.'
    )
    public static void sendWhatsAppMessage(List<FlowInput> inputs) {
        // Enqueue one job with all inputs
        System.enqueueJob(new WhatsAppFlowSenderQueueable(inputs));
    }
}