import { LightningElement, api, track, wire } from 'lwc';
import getQuoteDetails from '@salesforce/apex/StandardQuoteController.getQuoteDetails';
import savePdfToQuote from '@salesforce/apex/StandardQuoteController.savePdfToQuote';
import sendQuoteEmail from '@salesforce/apex/StandardQuoteController.sendQuoteEmail';
import getQuoteAttachments from '@salesforce/apex/StandardQuoteController.getQuoteAttachments';
import { CloseActionScreenEvent } from 'lightning/actions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import LightningConfirm from 'lightning/confirm';
import { loadScript } from 'lightning/platformResourceLoader';
import JSPDF from '@salesforce/resourceUrl/jsPDF';
import jspdfAutotable from '@salesforce/resourceUrl/jspdfAutotable';
import TopLetterheadImage from '@salesforce/resourceUrl/TopLetterheadImage';
import BottomLetterheadImage from '@salesforce/resourceUrl/BottomLetterheadImage';
import HeaderBase64 from '@salesforce/resourceUrl/TopLetterheadBase64';
import FooterBase64 from '@salesforce/resourceUrl/BottomLetterheadBase64';

export default class StandardQuoteGenerator extends LightningElement {
    @api recordId;
    @track quoteData = {};
    @track lineItems = [];
    @track attachments = [];
    @track isLoading = false;
    @track isPdfGenerating = false;
    @track pdfReady = false;
    @track generationTimer = 0;  // Timer countdown
    @track timerInterval = null;  // Timer interval reference

initialized = false;

jsPdfInitialized = false;
jspdfAutotableInitialized = false;

headerBase64 = null;
footerBase64 = null;

    currencyFormatter = new Intl.NumberFormat('en-IN', {
        style: 'currency',
        currency: 'INR',
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
    });

    get noAttachments() {
        return this.attachments.length === 0;
    }

    get isDataLoaded() {
        return this.quoteData && this.quoteData.number;
    }

    get disableGeneratePdf() {
        return !this.pdfReady || this.isPdfGenerating;
    }

    get generateButtonLabel() {
        if (!this.pdfReady) {
            return 'Preparing PDF...';
        }
        if (this.isPdfGenerating && this.generationTimer > 0) {
            return `Generating... (${this.generationTimer}s)`;
        }
        if (this.isPdfGenerating) {
            return 'Saving PDF...';
        }
        return 'Generate PDF';
    }

    @wire(getQuoteDetails, { quoteId: '$recordId' })
    wiredQuote({ data, error }) {
        if (data) {
            const quote = data[0];
            const owner = quote.Owner || {};
            const account = quote.Account || {};

            const totalPrice = Number(quote.TotalPrice) || 0;
            const tax = Number(quote.Tax) || 0;
            const grandTotal = totalPrice + tax;

            this.quoteData = {
                id: quote.Id,
                name: quote.Name,
                number: quote.QuoteNumber,
                status: quote.Status,
                createdDate: quote.CreatedDate ? this.formatDate(quote.CreatedDate) : '',
                expirationDate: quote.ExpirationDate ? this.formatDate(quote.ExpirationDate) : '',
                email: quote.Email || '',
                phone: quote.Phone || '',
                owner: {
                    name: this.sanitizeText(owner.Name || ''),
                    email: this.sanitizeText(owner.Email || ''),
                    phone: this.sanitizeText(owner.Phone || '')
                },
                account: {
                    name: this.sanitizeText(account.Name || ''),
                    billingStreet: this.sanitizeText(account.BillingStreet || ''),
                    billingCity: this.sanitizeText(account.BillingCity || ''),
                    billingState: this.sanitizeText(account.BillingState || ''),
                    billingCountry: this.sanitizeText(account.BillingCountry || ''),
                    billingPostalCode: this.sanitizeText(account.BillingPostalCode || '')
                },
                subtotal: this.currencyFormatter.format(totalPrice),
                tax: this.currencyFormatter.format(tax),
                grandTotal: this.currencyFormatter.format(grandTotal),
                totalPriceRaw: totalPrice,
                taxRaw: tax,
                grandTotalRaw: grandTotal
            };

            this.lineItems = (quote.QuoteLineItems || []).map((item, index) => {
                const quantity = Number(item.Quantity) || 0;
                const unitPrice = Number(item.UnitPrice) || 0;
                const totalPrice = Number(item.TotalPrice) || 0;

                return {
                    lineNumber: index + 1,
                    productName: this.sanitizeText(item.Display_Name__c || item.Product2?.Name || ''),
                    //productDescription: this.sanitizeText(item.comment_description__c || item.Product2?.Description || item.Description || ''),
                    duration: this.sanitizeText(item.Duration__c || ''),
                    quantity: quantity,
                    unitPrice: unitPrice.toFixed(2),
                    totalPrice: totalPrice.toFixed(2)
                };
            });
        }

        if (error) {
            console.error(error);
            this.showToast('Error', 'Unable to load Quote', 'error');
        }
    }

    @wire(getQuoteAttachments, { quoteId: '$recordId' })
    wiredAttachments({ data }) {
        if (data) {
            this.attachments = data;
        }
    }


    formatDate(dateValue) {
        if (!dateValue) {
            return '';
        }
        const date = new Date(dateValue);
        return date.toLocaleDateString('en-IN', {
            day: '2-digit',
            month: 'short',
            year: 'numeric'
        });
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    closeAction() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    sanitizeText(text) {
        if (!text) return '';
        return text
            .replace(/\uFEFF/g, '')
            .replace(/\uFFFE/g, '')
            .replace(/\u00FEFF/g, '')
            .replace(/[\u0000-\u001F\u007F-\u009F]/g, '')
            .replace(/^,\s*/, '')
            .replace(/,\s*$/, '')
            .trim();
    }

    get disableGeneratePdf() {
    return !this.pdfReady ||
           !this.headerBase64 ||
           !this.footerBase64 ||
           this.isPdfGenerating;
}

async renderedCallback() {

    if (this.initialized) {
        return;
    }

    this.initialized = true;

    try {

        // Load JS libraries
        await Promise.all([
            loadScript(this, JSPDF + '/unpkg/jspdf.umd.min.js'),
            loadScript(this, jspdfAutotable)
        ]);

        if (!window.jspdf) {
            throw new Error('jsPDF failed to load.');
        }

        const { jsPDF } = window.jspdf;

        if (window.jspdf.autoTable) {
            jsPDF.API.autoTable = window.jspdf.autoTable;
        } else if (window.autoTable) {
            jsPDF.API.autoTable = window.autoTable;
        }

        if (typeof jsPDF.API.autoTable !== 'function') {
            throw new Error('AutoTable failed to initialize.');
        }

        this.jsPdfInitialized = true;
        this.jspdfAutotableInitialized = true;

        // Convert both images while user is reading the quote
const [header,footer] = await Promise.all([
    fetch(HeaderBase64).then(r => r.text()),
    fetch(FooterBase64).then(r => r.text())
]);

this.headerBase64 = header;
this.footerBase64 = footer; 

this.pdfReady = true;

        console.log('PDF Engine Ready');

    }
    catch (error) {

        console.error(error);

        this.pdfReady = false;

        this.showToast(
            'Error',
            'Unable to initialize PDF engine.',
            'error'
        );
    }
}

    // START TIMER
    startTimer() {
        this.generationTimer = 20;  // Start at 20 seconds
        this.timerInterval = setInterval(() => {
            this.generationTimer--;
            if (this.generationTimer < 0) {
                clearInterval(this.timerInterval);
                this.generationTimer = 0;
            }
        }, 1000);
    }

    // STOP TIMER
    stopTimer() {
        if (this.timerInterval) {
            clearInterval(this.timerInterval);
            this.timerInterval = null;
        }
        this.generationTimer = 0;
    }

    async handleGeneratePdf() {
        if (!this.jspdfAutotableInitialized) {
            this.showToast('Error', 'PDF Library is still loading.', 'error');
            return;
        }

        this.isPdfGenerating = true;
        this.startTimer();  // START TIMER

        // Use requestAnimationFrame to ensure UI updates before heavy work
        requestAnimationFrame(async () => {
            try {
                const pdf = await this.generatePdfContent();
                const base64 = pdf.output('datauristring').split(',')[1];

                await savePdfToQuote({
                    quoteId: this.recordId,
                    pdfContent: base64
                });

                this.showToast('Success', 'Quote generated and saved successfully!', 'success');
            } catch (error) {
                console.error(error);
                this.showToast('Error', error.body?.message || error.message, 'error');
            } finally {
                this.isPdfGenerating = false;
                this.stopTimer();  // STOP TIMER
            }
        });
    }

    async handleSendEmail() {
        try {
            await sendQuoteEmail({ quoteId: this.recordId });
            this.showToast('Success', 'Email sent successfully.', 'success');
        } catch (error) {
            console.error(error);
            this.showToast('Error', error.body?.message || error.message, 'error');
        }
    }

drawHeader(pdf, pageWidth) {

    const headerHeight = 34;

pdf.addImage(
    this.headerBase64,
    'PNG',
    0,
    0,
    pageWidth,
    headerHeight
);

}

drawFooter(pdf, pageWidth, pageHeight) {

    const footerHeight = 60;

pdf.addImage(
    this.footerBase64,
    'PNG',
    0,
    pageHeight - footerHeight,
    pageWidth,
    footerHeight
);

}

    async generatePdfContent() {
        return new Promise(async (resolve, reject) => {
            try {
                const { jsPDF } = window.jspdf;
                const pdf = new jsPDF({
                    orientation: 'portrait',
                    unit: 'mm',
                    format: 'a4',
                    compress: true
                });

                const pageWidth = pdf.internal.pageSize.getWidth();
                const pageHeight = pdf.internal.pageSize.getHeight();
                const margin = 10;
                
                // CONTENT BOUNDARY - Stop before footer
                const footerHeight = 60;
                const contentMaxY = pageHeight - footerHeight - 10;
                
                let y = 44;

                /**** PAGE 1 - HEADER ****/
                this.drawHeader(pdf, pageWidth);

                /**** TITLE - IN HEADER ****/
                pdf.setFillColor(24, 45, 86);
                pdf.roundedRect(58, 10, 94, 10, 2, 2, 'F');
                pdf.setTextColor(255);
                pdf.setFontSize(18);
                pdf.setFont('helvetica', 'bold');
                pdf.text('QUOTATION', pageWidth / 2, 18, { align: 'center' });

                pdf.setTextColor(0);
                y = 38;  // MOVED UP from 52 to use space better

                /**** QUOTE DETAILS ****/
                pdf.setFillColor(247, 249, 252);
                pdf.roundedRect(margin, y, 90, 20, 2, 2, 'F');

                pdf.setFontSize(9);
                pdf.setFont('helvetica', 'bold');
                pdf.text('Quote Number', margin + 4, y + 6);
                pdf.text('Created Date', margin + 4, y + 12);

                pdf.setFont('helvetica', 'normal');
                pdf.text(this.quoteData.number || '-', 44, y + 6);
                pdf.text(this.quoteData.createdDate || '-', 44, y + 12);

                /**** PREPARED BY ****/
                const preparedByX = pageWidth - 100;  // Reference x-axis
                pdf.setFillColor(247, 249, 252);
                pdf.roundedRect(preparedByX, y, 90, 20, 2, 2, 'F');

                pdf.setFont('helvetica', 'bold');
                pdf.text('Prepared By', preparedByX + 4, y + 6);
                pdf.text('Email', preparedByX + 4, y + 12);
                pdf.setFont('helvetica', 'normal');
                pdf.text(this.quoteData.owner.name || '', preparedByX + 35, y + 6);
                pdf.text(this.quoteData.owner.email || '', preparedByX + 35, y + 12);

                y += 20;

                /**** BILL TO - ALIGNED WITH QUOTE DETAILS (LEFT) ****/
                pdf.setFillColor(252, 252, 252);
                pdf.roundedRect(margin, y, 90, 28, 2, 2, 'F');

                pdf.setFont('helvetica', 'bold');
                pdf.text('Bill To', margin + 4, y + 6);
                pdf.setFont('helvetica', 'normal');

                let customerY = y + 12;
                [
                    this.quoteData.account.name,
                    this.quoteData.account.billingStreet,
                    this.quoteData.account.billingCity + ', ' + this.quoteData.account.billingState,
                    this.quoteData.account.billingPostalCode,
                    this.quoteData.account.billingCountry
                ].forEach(line => {
                    if (line && line !== ', ') {
                        pdf.text(line, margin + 4, customerY);
                        customerY += 4;
                    }
                });

                /**** SHIP TO - ALIGNED WITH PREPARED BY (RIGHT) ****/
                pdf.setFillColor(252, 252, 252);
                pdf.roundedRect(preparedByX, y, 90, 28, 2, 2, 'F');

                pdf.setFont('helvetica', 'bold');
                pdf.text('Ship To', preparedByX + 4, y + 6);
                pdf.setFont('helvetica', 'normal');

                let shipY = y + 12;
                [
                    this.quoteData.account.name,
                    this.quoteData.account.billingStreet,
                    this.quoteData.account.billingCity + ', ' + this.quoteData.account.billingState,
                    this.quoteData.account.billingPostalCode,
                    this.quoteData.account.billingCountry
                ].forEach(line => {
                    if (line && line !== ', ') {
                        pdf.text(line, preparedByX + 4, shipY);
                        shipY += 4;
                    }
                });

                y += 32;

                /**** QUOTE ITEMS ****/
                pdf.setFontSize(11);
                pdf.setFont('helvetica', 'bold');
                pdf.setTextColor(24, 45, 86);
                pdf.text('Quote Items', margin, y);

                y += 5;

                // CHECK if table will fit
                if (y + 30 > contentMaxY) {
                    pdf.addPage();
                    this.drawHeader(pdf, pageWidth);
                    y = 45;
                    pdf.setFontSize(11);
                    pdf.setFont('helvetica', 'bold');
                    pdf.setTextColor(24, 45, 86);
                    pdf.text('Quote Items', margin, y);
                    y += 5;
                }

                const rows = [];
                this.lineItems.forEach(item => {
                    const cleanProductName = this.sanitizeText(item.productName);
                    //const cleanDescription = this.sanitizeText(item.productDescription);
                    const cleanDuration = this.sanitizeText(item.duration);

                    rows.push([
                        item.lineNumber.toString(),
                        cleanProductName,
                        //cleanDescription || '',
                        cleanDuration || '',
                        item.quantity.toFixed(2),
                        'Rs. ' + parseFloat(item.unitPrice).toLocaleString('en-IN', {
                            minimumFractionDigits: 2,
                            maximumFractionDigits: 2
                        }),
                        'Rs. ' + parseFloat(item.totalPrice).toLocaleString('en-IN', {
                            minimumFractionDigits: 2,
                            maximumFractionDigits: 2
                        })
                    ]);
                });

                pdf.autoTable({
                    startY: y,
                    theme: 'grid',
                    head: [['#', 'Product', 'Duration', 'Qty', 'Unit Price', 'Amount']],//'Description',
                    body: rows,
                    margin: { left: margin, right: margin },
                    headStyles: {
                        fillColor: [24, 45, 86],
                        textColor: [255, 255, 255],
                        fontStyle: 'bold',
                        halign: 'center',
                        fontSize: 9
                    },
                    styles: {
                        fontSize: 8,
                        cellPadding: 3,
                        overflow: 'linebreak',
                        valign: 'middle',
                        font: 'helvetica'
                    },
                    alternateRowStyles: {
                        fillColor: [248, 250, 253]
                    },
                    columnStyles: {
                        0: { cellWidth: 10, halign: 'center' },
                        1: { cellWidth: 65, overflow: 'linebreak' },
                        //2: { cellWidth: 35, overflow: 'linebreak' },
                        2: { cellWidth: 30, halign: 'center' },
                        3: { cellWidth: 20.5, halign: 'center' },
                        4: { cellWidth: 32, halign: 'center' },
                        5: { cellWidth: 32, halign: 'center' }
                    }
                });

                y = pdf.lastAutoTable.finalY + 6;

                // CHECK if totals will fit
                if (y + 35 > contentMaxY) {
                    pdf.addPage();
                    this.drawHeader(pdf, pageWidth);
                    y = 45;
                }

                /**** TOTALS - ALIGNED WITH UNIT PRICE & AMOUNT COLUMNS ****/
                // Table column structure:
                // 0: 10mm (#) | 1: 65mm (Product) | 2: 30mm (Duration) | 3: 12mm (Qty) | 4: 30mm (Unit Price) | 5: 33mm (Amount)
                // Unit Price column starts at: margin(10) + 10 + 65 + 30 + 12 = 127
                const unitPriceColStart = margin + 10 + 65 + 30 + 12;  // 127mm
                const tableRightEdge = pageWidth - margin;  // 190mm
                const totalBoxWidth = tableRightEdge - unitPriceColStart;  // 63mm (matches Unit Price + Amount columns)

                pdf.setFillColor(245, 248, 255);
                pdf.roundedRect(unitPriceColStart, y, totalBoxWidth, 30, 2, 2, 'F');

                pdf.setFontSize(9);
                pdf.setFont('helvetica', 'bold');
                pdf.text('Subtotal', unitPriceColStart + 4, y + 7);
                pdf.setFont('helvetica', 'normal');
                pdf.text('Rs. ' + this.quoteData.totalPriceRaw.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 }), tableRightEdge - 3, y + 7, { align: 'right' });

                pdf.setFont('helvetica', 'bold');
                pdf.text('Tax', unitPriceColStart + 4, y + 15);
                pdf.setFont('helvetica', 'normal');
                pdf.text('Rs. ' + this.quoteData.taxRaw.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 }), tableRightEdge - 3, y + 15, { align: 'right' });

                pdf.setDrawColor(180);
                pdf.line(unitPriceColStart + 3, y + 21, tableRightEdge - 3, y + 21);

                pdf.setFontSize(11);
                pdf.setFont('helvetica', 'bold');
                pdf.setTextColor(24, 45, 86);
                pdf.text('TOTAL', unitPriceColStart + 4, y + 27);
                pdf.text('Rs. ' + this.quoteData.grandTotalRaw.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 }), tableRightEdge - 3, y + 27, { align: 'right' });

                y += 45;

                /**** SIGNATURES ****/
                if (y + 25 > contentMaxY) {
                    pdf.addPage();
                    this.drawHeader(pdf, pageWidth);
                    y = 45;
                }

                pdf.setTextColor(0);
                pdf.setFont('helvetica', 'bold');
                pdf.setFontSize(10);
                pdf.text('Prepared By', margin, y);
                pdf.text('Accepted By', pageWidth - 60, y);

                y += 16;

                pdf.line(margin, y, margin + 50, y);
                pdf.line(pageWidth - 60, y, pageWidth - 10, y);

                y += 4;

                pdf.setFont('helvetica', 'normal');
                pdf.setFontSize(9);
                pdf.text(this.quoteData.owner.name, margin, y);
                pdf.text('Customer Signature', pageWidth - 60, y);

                /**** ADD HEADER / FOOTER ON ALL PAGES ****/
                const pages = pdf.internal.getNumberOfPages();

                for (let i = 1; i <= pages; i++) {
                    pdf.setPage(i);
                    this.drawHeader(pdf, pageWidth);
                    this.drawFooter(pdf, pageWidth, pageHeight);

                    pdf.setFontSize(8);
                    pdf.setTextColor(120);
                    pdf.text(`Page ${i} of ${pages}`, pageWidth - 12, pageHeight - 3, { align: 'right' });
                }

                resolve(pdf);

            } catch (error) {
                console.error('PDF Generation Error:', error);
                reject(error);
            }
        });
    }
}