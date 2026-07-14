importScripts('jspdf.umd.min.js');
importScripts('jspdf.plugin.autotable.js');

self.onmessage = function (event) {

    try {

        const { jsPDF } = self.jspdf;

        const pdf = new jsPDF({
            orientation: 'portrait',
            unit: 'mm',
            format: 'a4'
        });

        pdf.setFontSize(18);
        pdf.text('Web Worker is Working!', 20, 20);

        pdf.setFontSize(12);
        pdf.text('Quote : ' + event.data.quoteData.number, 20, 35);

        const pdfBytes = pdf.output('arraybuffer');

        self.postMessage(
            {
                success: true,
                pdfBytes: pdfBytes
            },
            [pdfBytes]
        );

    }
    catch (e) {

        self.postMessage({
            success: false,
            message: e.message
        });

    }

};