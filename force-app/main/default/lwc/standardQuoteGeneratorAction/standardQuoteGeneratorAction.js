import { LightningElement, api, track } from 'lwc';

import getQuoteDetails from '@salesforce/apex/StandardQuoteController.getQuoteDetails';
import savePdfToQuote from '@salesforce/apex/StandardQuoteController.savePdfToQuote';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import { loadScript } from 'lightning/platformResourceLoader';

import JSPDF from '@salesforce/resourceUrl/jsPDF';
import jspdfAutotable from '@salesforce/resourceUrl/jspdfAutotable2';

import HeaderBase64 from '@salesforce/resourceUrl/TopLetterheadBase64';
import FooterBase64 from '@salesforce/resourceUrl/BottomLetterheadBase64';

export default class StandardQuoteGeneratorAction extends LightningElement {

    @api recordId;

    @track quoteData = {};
    @track lineItems = [];

    pdfReady = false;
    jsInitialized = false;

    headerBase64;
    footerBase64;

    currencyFormatter = new Intl.NumberFormat('en-IN', {
        style: 'currency',
        currency: 'INR',
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
    });

    @api
    async invoke() {

        try {

            this.dispatchEvent(
            new ShowToastEvent({
            title: 'Generating PDF',
            message: 'Your quote PDF is being generated. Please wait...',
            variant: 'info',
            mode: 'pester'
            })
            );

            await this.initializePdfEngine();

            await this.loadQuoteData();

            const pdf = await this.generatePdfContent();

            const base64 = pdf.output('datauristring').split(',')[1];

            await savePdfToQuote({
                quoteId: this.recordId,
                pdfContent: base64
            });

            this.showToast(
                'Success',
                'Quote generated successfully.',
                'success'
            );

        }
        catch (error) {

            console.error(error);

            this.showToast(
                'Error',
                error.body?.message || error.message,
                'error'
            );
        }
    }

    async initializePdfEngine() {

        if (this.pdfReady) {
            return;
        }

        await Promise.all([
            loadScript(this, JSPDF + '/unpkg/jspdf.umd.min.js'),
            loadScript(this, jspdfAutotable)
        ]);

        console.log('window.jspdf =', window.jspdf);
console.log('window.autoTable =', window.autoTable);
console.log('window.jspdf?.autoTable =', window.jspdf?.autoTable);

        if (!window.jspdf) {
            throw new Error('Unable to load jsPDF.');
        }

        const { jsPDF } = window.jspdf;

        if (window.jspdf.autoTable) {
            jsPDF.API.autoTable = window.jspdf.autoTable;
        }
        else if (window.autoTable) {
            jsPDF.API.autoTable = window.autoTable;
        }

        if (typeof jsPDF.API.autoTable !== 'function') {
            throw new Error('AutoTable failed to initialize.');
        }

        const [header, footer] = await Promise.all([
            fetch(HeaderBase64).then(r => r.text()),
            fetch(FooterBase64).then(r => r.text())
        ]);

        this.headerBase64 = header;
        this.footerBase64 = footer;

        this.pdfReady = true;
    }

    async loadQuoteData() {

        const data = await getQuoteDetails({
            quoteId: this.recordId
        });

        const quote = data[0];

        const owner = quote.Owner || {};
        const account = quote.Account || {};

        const totalPrice = Number(quote.TotalPrice) || 0;
        const tax = Number(quote.Tax) || 0;

        this.quoteData = {

            id: quote.Id,
            name: quote.Name,
            number: quote.QuoteNumber,
            status: quote.Status,

            createdDate: quote.CreatedDate
                ? this.formatDate(quote.CreatedDate)
                : '',

            expirationDate: quote.ExpirationDate
                ? this.formatDate(quote.ExpirationDate)
                : '',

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

            totalPriceRaw: totalPrice,
            taxRaw: tax,
            grandTotalRaw: totalPrice + tax
        };

        this.lineItems = (quote.QuoteLineItems || []).map((item, index) => ({

            lineNumber: index + 1,

            productName: this.sanitizeText(
                item.Display_Name__c ||
                item.Product2?.Name ||
                ''
            ),

            duration: this.sanitizeText(
                item.Duration__c || ''
            ),

            quantity: Number(item.Quantity) || 0,

            unitPrice: Number(item.UnitPrice) || 0,

            totalPrice: Number(item.TotalPrice) || 0

        }));
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({
                title,
                message,
                variant
            })
        );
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

    sanitizeText(text) {

        if (!text) {
            return '';
        }

        return text
            .replace(/\uFEFF/g, '')
            .replace(/\uFFFE/g, '')
            .replace(/\u00FEFF/g, '')
            .replace(/[\u0000-\u001F\u007F-\u009F]/g, '')
            .replace(/^,\s*/, '')
            .replace(/,\s*$/, '')
            .trim();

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
                const footerHeight = 60;
                const contentMaxY = pageHeight - footerHeight - 10;

                let y = 44;

                /******** HEADER ********/

                this.drawHeader(pdf, pageWidth);

                pdf.setFillColor(24, 45, 86);
                pdf.roundedRect(58, 10, 94, 10, 2, 2, 'F');

                pdf.setTextColor(255);
                pdf.setFontSize(18);
                pdf.setFont('helvetica', 'bold');

                pdf.text(
                    'QUOTATION',
                    pageWidth / 2,
                    18,
                    { align: 'center' }
                );

                pdf.setTextColor(0);

                y = 38;

                /******** QUOTE DETAILS ********/

                pdf.setFillColor(247, 249, 252);

                pdf.roundedRect(
                    margin,
                    y,
                    90,
                    20,
                    2,
                    2,
                    'F'
                );

                pdf.setFontSize(9);
                pdf.setFont('helvetica', 'bold');

                pdf.text('Quote Number', margin + 4, y + 6);
                pdf.text('Created Date', margin + 4, y + 12);

                pdf.setFont('helvetica', 'normal');

                pdf.text(
                    this.quoteData.number || '-',
                    44,
                    y + 6
                );

                pdf.text(
                    this.quoteData.createdDate || '-',
                    44,
                    y + 12
                );

                /******** PREPARED BY ********/

                const preparedByX = pageWidth - 100;

                pdf.setFillColor(247, 249, 252);

                pdf.roundedRect(
                    preparedByX,
                    y,
                    90,
                    20,
                    2,
                    2,
                    'F'
                );

                pdf.setFont('helvetica', 'bold');

                pdf.text(
                    'Prepared By',
                    preparedByX + 4,
                    y + 6
                );

                pdf.text(
                    'Email',
                    preparedByX + 4,
                    y + 12
                );

                pdf.setFont('helvetica', 'normal');

                pdf.text(
                    this.quoteData.owner.name,
                    preparedByX + 35,
                    y + 6
                );

                pdf.text(
                    this.quoteData.owner.email,
                    preparedByX + 35,
                    y + 12
                );

                y += 20;

                /******** BILL TO ********/

                pdf.setFillColor(252, 252, 252);

                pdf.roundedRect(
                    margin,
                    y,
                    90,
                    28,
                    2,
                    2,
                    'F'
                );

                pdf.setFont('helvetica', 'bold');

                pdf.text(
                    'Bill To',
                    margin + 4,
                    y + 6
                );

                pdf.setFont('helvetica', 'normal');

                let customerY = y + 12;

                [
                    this.quoteData.account.name,
                    this.quoteData.account.billingStreet,
                    this.quoteData.account.billingCity +
                        ', ' +
                        this.quoteData.account.billingState,
                    this.quoteData.account.billingPostalCode,
                    this.quoteData.account.billingCountry
                ].forEach(line => {

                    if (line && line !== ', ') {

                        pdf.text(
                            line,
                            margin + 4,
                            customerY
                        );

                        customerY += 4;

                    }

                });

                /******** SHIP TO ********/

                pdf.setFillColor(252, 252, 252);

                pdf.roundedRect(
                    preparedByX,
                    y,
                    90,
                    28,
                    2,
                    2,
                    'F'
                );

                pdf.setFont('helvetica', 'bold');

                pdf.text(
                    'Ship To',
                    preparedByX + 4,
                    y + 6
                );

                pdf.setFont('helvetica', 'normal');

                let shipY = y + 12;

                [
                    this.quoteData.account.name,
                    this.quoteData.account.billingStreet,
                    this.quoteData.account.billingCity +
                        ', ' +
                        this.quoteData.account.billingState,
                    this.quoteData.account.billingPostalCode,
                    this.quoteData.account.billingCountry
                ].forEach(line => {

                    if (line && line !== ', ') {

                        pdf.text(
                            line,
                            preparedByX + 4,
                            shipY
                        );

                        shipY += 4;

                    }

                });

                y += 32;

                // Continue in Part 3...

                                /******** QUOTE ITEMS ********/

                pdf.setFontSize(11);
                pdf.setFont('helvetica', 'bold');
                pdf.setTextColor(24, 45, 86);

                pdf.text(
                    'Quote Items',
                    margin,
                    y
                );

                y += 5;

                if (y + 30 > contentMaxY) {

                    pdf.addPage();

                    this.drawHeader(pdf, pageWidth);

                    y = 45;

                    pdf.setFontSize(11);
                    pdf.setFont('helvetica', 'bold');
                    pdf.setTextColor(24, 45, 86);

                    pdf.text(
                        'Quote Items',
                        margin,
                        y
                    );

                    y += 5;
                }

                const rows = [];

                this.lineItems.forEach(item => {

                    rows.push([
                        item.lineNumber.toString(),
                        this.sanitizeText(item.productName),
                        this.sanitizeText(item.duration),
                        item.quantity.toFixed(2),
                        'Rs. ' + item.unitPrice.toLocaleString('en-IN', {
                            minimumFractionDigits: 2,
                            maximumFractionDigits: 2
                        }),
                        'Rs. ' + item.totalPrice.toLocaleString('en-IN', {
                            minimumFractionDigits: 2,
                            maximumFractionDigits: 2
                        })
                    ]);

                });

                pdf.autoTable({

                    startY: y,

                    theme: 'grid',

                    head: [[
                        '#',
                        'Product',
                        'Duration',
                        'Qty',
                        'Unit Price',
                        'Amount'
                    ]],

                    body: rows,

                    margin: {
                        left: margin,
                        right: margin
                    },

                    headStyles: {
                        fillColor: [24,45,86],
                        textColor: [255,255,255],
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
                        fillColor: [248,250,253]
                    },

                    columnStyles: {

                        0:{
                            cellWidth:10,
                            halign:'center'
                        },

                        1:{
                            cellWidth:65,
                            overflow:'linebreak'
                        },

                        2:{
                            cellWidth:30,
                            halign:'center'
                        },

                        3:{
                            cellWidth:20.5,
                            halign:'center'
                        },

                        4:{
                            cellWidth:32,
                            halign:'center'
                        },

                        5:{
                            cellWidth:32,
                            halign:'center'
                        }

                    }

                });

                y = pdf.lastAutoTable.finalY + 6;

                /******** TOTALS ********/

                if (y + 35 > contentMaxY) {

                    pdf.addPage();

                    this.drawHeader(pdf, pageWidth);

                    y = 45;

                }

                const unitPriceColStart =
                    margin + 10 + 65 + 30 + 12;

                const tableRightEdge =
                    pageWidth - margin;

                const totalBoxWidth =
                    tableRightEdge - unitPriceColStart;

                pdf.setFillColor(245,248,255);

                pdf.roundedRect(
                    unitPriceColStart,
                    y,
                    totalBoxWidth,
                    30,
                    2,
                    2,
                    'F'
                );

                pdf.setFontSize(9);

                pdf.setFont('helvetica','bold');

                pdf.text(
                    'Subtotal',
                    unitPriceColStart + 4,
                    y + 7
                );

                pdf.setFont('helvetica','normal');

                pdf.text(
                    'Rs. ' + this.quoteData.totalPriceRaw.toLocaleString('en-IN',{
                        minimumFractionDigits:2,
                        maximumFractionDigits:2
                    }),
                    tableRightEdge - 3,
                    y + 7,
                    {align:'right'}
                );

                pdf.setFont('helvetica','bold');

                pdf.text(
                    'Tax',
                    unitPriceColStart + 4,
                    y + 15
                );

                pdf.setFont('helvetica','normal');

                pdf.text(
                    'Rs. ' + this.quoteData.taxRaw.toLocaleString('en-IN',{
                        minimumFractionDigits:2,
                        maximumFractionDigits:2
                    }),
                    tableRightEdge - 3,
                    y + 15,
                    {align:'right'}
                );

                pdf.setDrawColor(180);

                pdf.line(
                    unitPriceColStart + 3,
                    y + 21,
                    tableRightEdge - 3,
                    y + 21
                );

                pdf.setFontSize(11);

                pdf.setFont('helvetica','bold');

                pdf.setTextColor(24,45,86);

                pdf.text(
                    'TOTAL',
                    unitPriceColStart + 4,
                    y + 27
                );

                pdf.text(
                    'Rs. ' + this.quoteData.grandTotalRaw.toLocaleString('en-IN',{
                        minimumFractionDigits:2,
                        maximumFractionDigits:2
                    }),
                    tableRightEdge - 3,
                    y + 27,
                    {align:'right'}
                );

                y += 45;

                /******** SIGNATURES ********/

                if (y + 25 > contentMaxY) {

                    pdf.addPage();

                    this.drawHeader(pdf, pageWidth);

                    y = 45;

                }

                pdf.setTextColor(0);

                pdf.setFont('helvetica','bold');

                pdf.setFontSize(10);

                pdf.text(
                    'Prepared By',
                    margin,
                    y
                );

                pdf.text(
                    'Accepted By',
                    pageWidth - 60,
                    y
                );

                y += 16;

                pdf.line(
                    margin,
                    y,
                    margin + 50,
                    y
                );

                pdf.line(
                    pageWidth - 60,
                    y,
                    pageWidth - 10,
                    y
                );

                y += 4;

                pdf.setFont('helvetica','normal');

                pdf.setFontSize(9);

                pdf.text(
                    this.quoteData.owner.name,
                    margin,
                    y
                );

                pdf.text(
                    'Customer Signature',
                    pageWidth - 60,
                    y
                );

                /******** FOOTERS ********/

                const pages =
                    pdf.internal.getNumberOfPages();

                for(let i=1;i<=pages;i++){

                    pdf.setPage(i);

                    this.drawHeader(
                        pdf,
                        pageWidth
                    );

                    this.drawFooter(
                        pdf,
                        pageWidth,
                        pageHeight
                    );

                    pdf.setFontSize(8);

                    pdf.setTextColor(120);

                    pdf.text(
                        `Page ${i} of ${pages}`,
                        pageWidth - 12,
                        pageHeight - 3,
                        {align:'right'}
                    );

                }

                resolve(pdf);

            }
            catch(error){

                console.error(error);

                reject(error);

            }

        });

    }

}