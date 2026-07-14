import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import getMessages    from '@salesforce/apex/WhatsAppController.getMessages';
import sendMessage    from '@salesforce/apex/WhatsAppController.sendMessage';
import getTemplates   from '@salesforce/apex/WhatsAppController.getTemplates';
import getUploadConfig from '@salesforce/apex/WhatsAppController.getUploadConfig';
import saveFileToSalesforce from '@salesforce/apex/WhatsAppController.saveFileToSalesforce';
import deleteMessagesForMe from '@salesforce/apex/WhatsAppController.deleteMessagesForMe';
import setActiveChat from '@salesforce/apex/WhatsAppChatService.setActiveChat'; 
import clearActiveChat from '@salesforce/apex/WhatsAppChatService.clearActiveChat';

const WINDOW_DURATION_MS = 23 * 60 * 60 * 1000 + 59 * 60 * 1000; // 23h 59m

export default class WhatsappMessenger extends NavigationMixin(LightningElement) {

    @api recordId;

    @track messages         = [];
    @track messageText      = '';
    @track isLoading        = false;
    @track isRefreshing     = false;
    @track activeTab        = 'freeform';
    @track selectedTemplate = '';
    @track phoneNumber      = '';
    @track objectType       = '';
    @track lastInboundTime  = null;
    @track _templates       = [];
    @track isFullScreen     = false;
    @track attachedFile     = null;
    @track isUploading      = false;
    @track uploadedMediaId  = null;
    @track configLoaded     = false;
    @track contentDocumentId = null;
    @track selectionMode = false;
    @track selectedMessageIds = [];



    _metaToken   = '';
    _metaPhoneId = '';

    refreshInterval;
    timerInterval;

    // ── Lifecycle ────────────────────────────────────────────────────────────
    connectedCallback() {
        setActiveChat({ recordId: this.recordId });
        this.loadConfig();
        this.loadMessages();
        this.loadTemplates();
        this.refreshInterval = setInterval(() => this.loadMessages(), 10000);
        this.timerInterval   = setInterval(() => this.tickTimer(),    30000);
    }

    disconnectedCallback() {
        clearActiveChat();
        clearInterval(this.refreshInterval);
        clearInterval(this.timerInterval);
    }

    tickTimer() {
        this.lastInboundTime = this.lastInboundTime;
    }

handleClearTemplate() {

    this.selectedTemplate = '';

    const picklist =
        this.template.querySelector('.wa-template-select');

    if (picklist) {
        picklist.value = '';
    }
}

    // ── Config loading ────────────────────────────────────────────────────────
    loadConfig() {
        getUploadConfig()
            .then(result => {
                this._metaToken   = result.token;
                this._metaPhoneId = result.phoneNumberId;
                this.configLoaded = true;
            })
            .catch(error => {
                console.error('Config load error:', error);
            });
    }

    // ── Data loading ─────────────────────────────────────────────────────────
loadMessages() {
    // Save current scroll position before refresh
    const container = this.template.querySelector('.wa-messages');
    const prevScrollTop    = container ? container.scrollTop    : 0;
    const prevScrollHeight = container ? container.scrollHeight : 0;

    getMessages({ recordId: this.recordId })
        .then(result => {
            const prevCount  = this.messages.length;
            this.messages    = result.messages    || [];
            this.phoneNumber = result.phoneNumber || '';
            this.objectType  = result.objectType  || '';
            this.lastInboundTime = this.resolveLastInboundTime();

            if (!this.isWithinWindow && this.activeTab === 'freeform') {
                this.activeTab = 'template';
            }

            if (this.isRefreshing) {
                this.showToast('Refreshed', 'Messages up to date', 'success');
                this.isRefreshing = false;
            }

            const newCount = this.messages.length;

            if (newCount > prevCount) {
                // New messages arrived
                if (this._isNearBottom) {
                    // User was at bottom — scroll down to show new message
                    this.scrollToBottom();
                } else {
                    // User was scrolled up — restore their position
                    // eslint-disable-next-line @lwc/lwc/no-async-operation
                    setTimeout(() => {
                        const c = this.template.querySelector('.wa-messages');
                        if (c) {
                            // Keep same relative position from top
                            c.scrollTop = prevScrollTop + (c.scrollHeight - prevScrollHeight);
                        }
                    }, 100);
                }
            }
            // If no new messages — don't touch scroll at all
        })
        .catch(error => {
            console.error('Error loading messages:', error);
            if (this.isRefreshing) {
                this.showToast('Error', 'Failed to refresh messages', 'error');
                this.isRefreshing = false;
            }
        });
}

    loadTemplates() {
        getTemplates()
            .then(result => {
                this._templates = result.map(t => ({
                    value:    t.value,
                    label:    t.label,
                    preview:  t.preview,
                    language: t.language
                }));
            })
            .catch(error => {
                console.error('Error loading templates:', error);
            });
    }

    resolveLastInboundTime() {
        const inbound = this.messages
            .filter(m => m.type === 'Inbound' && m.timestamp)
            .map(m => new Date(m.timestamp).getTime())
            .sort((a, b) => b - a);
        return inbound.length > 0 ? inbound[0] : null;
    }

// Track if user is near bottom
_isNearBottom = true;

scrollToBottom() {
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    setTimeout(() => {
        const container = this.template.querySelector('.wa-messages');
        if (container) {
            container.scrollTop = container.scrollHeight;
        }
    }, 100);
}

// Call this on the messages container to track scroll position
handleMessagesScroll(event) {
    const container = event.target;
    const threshold = 80; // px from bottom
    this._isNearBottom = container.scrollHeight
        - container.scrollTop
        - container.clientHeight < threshold;
}

smartScroll() {
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    setTimeout(() => {
        const container = this.template.querySelector('.wa-messages');
        if (container && this._isNearBottom) {
            container.scrollTop = container.scrollHeight;
        }
    }, 100);
}

    // ── Fullscreen ───────────────────────────────────────────────────────────
    get rootClass() {
        return this.isFullScreen ? 'wa-root wa-root--fullscreen' : 'wa-root';
    }

    get panelClass() {
        return this.isFullScreen ? 'wa-panel wa-panel--fullscreen' : 'wa-panel';
    }

    get fullScreenTitle() {
        return this.isFullScreen ? 'Exit full screen' : 'Full screen';
    }

    toggleFullScreen() {
        this.isFullScreen = !this.isFullScreen;
        this.scrollToBottom();
    }

    // ── Window check ─────────────────────────────────────────────────────────
    get isWithinWindow() {
        if (!this.lastInboundTime) return false;
        return (Date.now() - this.lastInboundTime) < WINDOW_DURATION_MS;
    }

    get windowMsRemaining() {
        if (!this.lastInboundTime) return 0;
        return Math.max(0, WINDOW_DURATION_MS - (Date.now() - this.lastInboundTime));
    }

    get windowTimeRemaining() {
        if (!this.isWithinWindow) return 'Window closed';
        const ms  = this.windowMsRemaining;
        const hrs = Math.floor(ms / 3600000);
        const min = Math.floor((ms % 3600000) / 60000);
        if (hrs > 0) return `${hrs}h ${min}m remaining in window`;
        return `${min}m remaining in window`;
    }

    get windowTimerClass() {
        if (!this.isWithinWindow) return 'wa-timer--closed';
        const hrs = Math.floor(this.windowMsRemaining / 3600000);
        return hrs < 2 ? 'wa-timer--warning' : 'wa-timer--ok';
    }

    get windowDotClass() {
        return this.isWithinWindow ? 'wa-window-dot' : 'wa-window-dot--closed';
    }

    get windowLabel() {
        return this.isWithinWindow ? 'Window open' : 'Window closed';
    }

    get windowBadgeTitle() {
        return this.isWithinWindow
            ? 'Free-form messaging open — ' + this.windowTimeRemaining
            : 'The 24-hour window is closed. Use a template.';
    }

    // ── Tabs ──────────────────────────────────────────────────────────────────
    get isFreeFormActive() { return this.activeTab === 'freeform'; }
    get isTemplateActive()  { return this.activeTab === 'template'; }

    get freeFormTabClass() {
        return 'wa-tab' + (this.isFreeFormActive ? ' wa-tab--active' : '');
    }

    get templateTabClass() {
        return 'wa-tab' + (this.isTemplateActive ? ' wa-tab--active-tpl' : '');
    }

    get freeFormDotStyle() {
        return this.isWithinWindow ? '' : 'background:#C8C8C8;';
    }

    switchToFreeForm() {
        if (!this.isWithinWindow) return;
        this.activeTab = 'freeform';
    }

    switchToTemplate() {
        this.activeTab = 'template';
    }

    // ── Send controls ─────────────────────────────────────────────────────────
get canSendFreeForm() {

    const hasText =
        this.messageText.trim().length > 0;

    const hasFile =
        this.uploadedMediaId !== null;

    // IMPORTANT
    const sfFileReady =
        !this.attachedFile ||
        this.attachedFile.size > (3 * 1024 * 1024) ||
        this.contentDocumentId !== null;

    return this.isWithinWindow &&
           (hasText || hasFile) &&
           sfFileReady &&
           !this.isLoading &&
           !this.isUploading;
}

    get canSendTemplate() {
        return this.selectedTemplate !== '' && !this.isLoading;
    }

    // Inverse getters — LWC API 63 does not allow {!x} in templates
    get windowClosed()         { return !this.isWithinWindow; }
    get sendFreeFormDisabled() { return !this.canSendFreeForm; }
    get sendTemplateDisabled() { return !this.canSendTemplate; }

    // ── Header ────────────────────────────────────────────────────────────────
    get headerLabel() {
        if (!this.recordId) return 'WhatsApp';
        const prefix = this.recordId.substring(0, 3);
        if (prefix === '00Q') return 'WhatsApp — Lead';
        if (prefix === '006') return 'WhatsApp — Opportunity';
        if (prefix === '003') return 'WhatsApp — Contact';
        return 'WhatsApp';
    }

    // ── Templates ─────────────────────────────────────────────────────────────
    get templateOptions() {
        return this._templates;
    }

    get templatePreviewText() {
        const tpl = this._templates.find(t => t.value === this.selectedTemplate);
        return tpl ? tpl.preview : '';
    }

    // ── Attachment getters ────────────────────────────────────────────────────
    get attachedFileName() {
        return this.attachedFile ? this.attachedFile.name : '';
    }

    get attachedFileIcon() {
        if (!this.attachedFile) return '';
        const type = this.attachedFile.type || '';
        if (type.startsWith('image/')) return '🖼️';
        if (type.startsWith('video/')) return '🎬';
        if (type.startsWith('audio/')) return '🎵';
        return '📄';
    }

    get uploadReady()   { return !this.isUploading && this.uploadedMediaId !== null; }
    get showPaperclip() { return !this.isUploading && this.uploadedMediaId === null; }

    // ── Attachment handlers ───────────────────────────────────────────────────
    handleAttachClick() {
        if (!this.configLoaded) {
            this.showToast('Please wait', 'Component is still loading', 'warning');
            return;
        }
        const input = this.template.querySelector('.wa-file-input');
        if (input) input.click();
    }

toggleSelectionMode() {

    this.selectionMode =
        !this.selectionMode;

    this.selectedMessageIds = [];
}

handleMessageSelection(event) {

    const id =
        event.target.dataset.id;

    if (event.target.checked) {

        this.selectedMessageIds = [
            ...this.selectedMessageIds,
            id
        ];

    } else {

        this.selectedMessageIds =
            this.selectedMessageIds.filter(
                x => x !== id
            );
    }
}

handleDeleteSelected() {

    if (
        this.selectedMessageIds.length === 0
    ) {
        return;
    }

    deleteMessagesForMe({
        messageIds: this.selectedMessageIds
    })
    .then(() => {

        this.messages =
            this.messages.filter(
                m =>
                    !this.selectedMessageIds
                        .includes(m.id)
            );

        this.selectionMode = false;
        this.selectedMessageIds = [];

        this.showToast(
            'Deleted',
            'Messages removed',
            'success'
        );
    })
    .catch(error => {

        const msg =
            error?.body?.message ||
            'Delete failed';

        this.showToast(
            'Error',
            msg,
            'error'
        );
    });
}


    handleFileSelected(event) {

    const file = event.target.files[0];
    if (!file) return;

    const limitError = this.checkFileLimit(file);

    if (limitError) {
        this.showToast('File not allowed', limitError, 'error');
        return;
    }

    this.attachedFile = {
        name: file.name,
        type: file.type,
        size: file.size
    };

    // ALWAYS upload to Meta
    this.uploadToMeta(file);

    // ONLY small files get stored in Salesforce
    const MAX_SF_SIZE = 3 * 1024 * 1024;

    if (file.size <= MAX_SF_SIZE) {

        const reader = new FileReader();

        reader.onload = () => {

            const base64 = reader.result.split(',')[1];

            saveFileToSalesforce({
                fileName: file.name,
                base64Data: base64,
                parentId: this.recordId,
                contentType: file.type
            })
            .then(docId => {

                this.contentDocumentId = docId;

            })
            .catch(error => {

                console.error(JSON.stringify(error));

                this.showToast(
                    'Warning',
                    'WhatsApp send will work but Salesforce file save failed',
                    'warning'
                );
            });
        };

        reader.readAsDataURL(file);

    } else {

        this.contentDocumentId = null;

        this.showToast(
            'Info',
            'Large file will be sent via WhatsApp only',
            'info'
        );
    }
}



checkFileLimit(file) {
    const type = file.type || '';
    const size = file.size;
    const MB   = 1024 * 1024;

    if (type.startsWith('image/')) {
        if (!['image/jpeg', 'image/png'].includes(type))
            return 'Only JPEG and PNG images are supported';
        if (size > 5 * MB)
            return 'Image must be under 5 MB';
    } else if (type.startsWith('video/')) {
        if (!['video/mp4', 'video/3gpp'].includes(type))
            return 'Only MP4 and 3GPP videos are supported';
        if (size > 16 * MB)
            return 'Video must be under 16 MB';
    } else if (type.startsWith('audio/')) {
        const allowed = ['audio/aac','audio/mp4','audio/mpeg',
                         'audio/amr','audio/ogg'];
        if (!allowed.includes(type))
            return 'Unsupported audio format';
        if (size > 16 * MB)
            return 'Audio must be under 16 MB';
    } else if (type === 'image/webp') {
        if (size > 500 * 1024)
            return 'Sticker must be under 500 KB';
    } else {
        // Document
        const allowed = [
            'application/pdf',
            'application/msword',
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'application/vnd.ms-powerpoint',
            'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'application/vnd.ms-excel',
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        ];
        if (!allowed.includes(type))
            return 'Unsupported document format';
        if (size > 90 * MB)
            return 'Document must be under 90 MB';
    }
    return null; // no error
}

    handleRemoveAttachment() {
        this.attachedFile    = null;
        this.uploadedMediaId = null;
        this.isUploading     = false;
        this.contentDocumentId = null;
        const input = this.template.querySelector('.wa-file-input');
        if (input) input.value = '';
    }

    // ── Upload directly to Meta from browser ─────────────────────────────────
    uploadToMeta(file) {
        this.isUploading = true;

        const formData = new FormData();
        formData.append('messaging_product', 'whatsapp');
        formData.append('type', file.type);
        formData.append('file', file, file.name);

        fetch(
            `https://graph.facebook.com/v25.0/${this._metaPhoneId}/media`,
            {
                method:  'POST',
                headers: { 'Authorization': 'Bearer ' + this._metaToken },
                body:    formData
            }
        )
        .then(res => res.json())
        .then(data => {
            if (data.id) {
                this.uploadedMediaId = data.id;
                this.showToast('Ready', 'File uploaded — click Send', 'success');
            } else {
                console.error('Meta upload error:', JSON.stringify(data));
                this.showToast(
                    'Upload failed',
                    data.error?.message || 'Unknown error',
                    'error'
                );
                this.attachedFile = null;
            }
        })
        .catch(error => {
            console.error('Fetch error:', error);
            this.showToast('Upload failed', error.message || 'Network error', 'error');
            this.attachedFile = null;
        })
        .finally(() => { this.isUploading = false; });
    }

    // ── Handlers ──────────────────────────────────────────────────────────────
    handleRefresh() {
        this.isRefreshing = true;
        this.loadMessages();
    }

    handleMessageChange(event) {
        this.messageText = event.target.value;
    }

    handleTemplateChange(event) {
        this.selectedTemplate = event.target.value;
    }

handleSendFreeForm() {
    if (!this.canSendFreeForm) return;
    this.isLoading = true;

    sendMessage({
        recordId:       this.recordId,
        messageBody:    this.messageText,
        templateName:   null,
        mediaId:        this.uploadedMediaId  || null,
        attachmentName: this.attachedFile ? this.attachedFile.name   : null,
        attachmentType: this.attachedFile ? this.attachedFile.type   : null,
        contentDocumentId: this.contentDocumentId
        //attachmentB64:  this.attachedFile ? this.attachedFile.base64 : null
    })
    .then(() => {
        this.messageText     = '';
        this.attachedFile    = null;
        this.uploadedMediaId = null;
        this.contentDocumentId = null;

        const textarea = this.template.querySelector('.wa-textarea');
        if (textarea) textarea.value = '';
        const fileInput = this.template.querySelector('.wa-file-input');
        if (fileInput) fileInput.value = '';

        //this.showToast('Sent', 'Message delivered', 'success');
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => this.loadMessages(), 2000);
    })
    .catch(error => {
        const msg = error?.body?.message || 'Failed to send message';
        this.showToast('Error', msg, 'error');
    })
    .finally(() => { this.isLoading = false; });
}

    handleSendTemplate() {
        if (!this.canSendTemplate) return;
        this.isLoading = true;

        const tpl = this._templates.find(t => t.value === this.selectedTemplate);

        sendMessage({
            recordId:       this.recordId,
            messageBody:    tpl ? tpl.preview : this.selectedTemplate,
            templateName:   this.selectedTemplate,
            mediaId:        null,
            attachmentName: null,
            attachmentType: null
        })
        .then(() => {
            this.selectedTemplate = '';
            this.showToast('Sent', 'Template message sent', 'success');
            // eslint-disable-next-line @lwc/lwc/no-async-operation
            setTimeout(() => this.loadMessages(), 2000);
        })
        .catch(error => {
            const msg = error?.body?.message || 'Failed to send template';
            this.showToast('Error', msg, 'error');
        })
        .finally(() => { this.isLoading = false; });
    }

    handleFilePreview(event) {
        event.preventDefault();
        const contentDocumentId = event.currentTarget.dataset.docId;
        const fileType          = event.currentTarget.dataset.fileType;
        const versionId         = event.currentTarget.dataset.versionId;

        const nonPreviewable = ['docx','doc','xlsx','xls','pptx','ppt','zip','csv'];

        if (nonPreviewable.includes(fileType)) {
            window.open('/sfc/servlet.shepherd/version/download/' + versionId, '_blank');
            return;
        }

        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: { pageName: 'filePreview' },
            state: { selectedRecordId: contentDocumentId }
        });
    }


/*handleDeleteForMe(event) {

    const messageId = event.target.value;

    deleteMessageForMe({ messageId })
        .then(() => {

            this.messages =
                this.messages.filter(
                    m => m.id !== messageId
                );

            this.showToast(
                'Deleted',
                'Message removed',
                'success'
            );
        })
        .catch(error => {

            const msg =
                error?.body?.message ||
                'Delete failed';

            this.showToast(
                'Error',
                msg,
                'error'
            );
        });
} */

    // ── Formatted messages ────────────────────────────────────────────────────
    get hasMessages() {
        return this.formattedMessages.length > 0;
    }

    get formattedMessages() {
        const mapped = this.messages.map(msg => {
            const isInbound = msg.type === 'Inbound';

            const files = (msg.files || []).map(file => ({
                ...file,
                isImage:    file.isImage    === 'true',
                isAudio:    file.isAudio    === 'true',
                isVideo:    file.isVideo    === 'true',
                isSticker:  file.isSticker  === 'true',
                isDocument: file.isDocument === 'true',
                thumbnailUrl: `/sfc/servlet.shepherd/version/renditionDownload?rendition=THUMB720BY480&versionId=${file.id}`
            }));

            const mediaType = (msg.mediaType || '').toLowerCase();
            const isMedia   = ['image','video','audio','document','sticker'].includes(mediaType);

            // ── Location parsing ──────────────────────────────────────
            const isLocation = mediaType === 'location';
            let locationName = '', locationAddress = '', locationMapUrl = '';

            if (isLocation && msg.body) {
                const latMatch = msg.body.match(/Lat:\s*([\d.-]+)/);
                const lngMatch = msg.body.match(/Lng:\s*([\d.-]+)/);
                const dashIdx  = msg.body.indexOf(' — ');
                const commaIdx = msg.body.indexOf(', ', dashIdx);

                const lat = latMatch ? latMatch[1] : '';
                const lng = lngMatch ? lngMatch[1] : '';

                if (dashIdx > -1) {
                    locationName = commaIdx > -1
                        ? msg.body.substring(dashIdx + 3, commaIdx)
                        : msg.body.substring(dashIdx + 3);
                }
                if (commaIdx > -1) {
                    locationAddress = msg.body.substring(commaIdx + 2);
                }
                locationMapUrl = `https://www.google.com/maps?q=${lat},${lng}`;
            }

            const mediaIconMap = {
                image: '🖼️', video: '🎬', audio: '🎵',
                document: '📄', sticker: '😊', location: '📍'
            };

            const mediaTypeLabelMap = {
                image: 'Image', video: 'Video', audio: 'Voice / Audio',
                document: 'Document', sticker: 'Sticker', location: 'Location'
            };

const statusIconMap = {
    Pending: '🕐',
    Sent: '✓',
    Delivered: '✓✓',
    Read: '✓✓',
    Failed: '✕'
};


            const statusClassMap = {
                Pending:   'wa-status--pending',
                Sent:      'wa-status--sent',
                Delivered: 'wa-status--delivered',
                Read:      'wa-status--read',
                Failed:    'wa-status--failed'
            };

            const ts = msg.timestamp ? new Date(msg.timestamp) : null;
            const formattedTime = ts
                ? ts.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
                : '';

            return {
                id:              msg.id,
                body:            msg.body,
                bodyWithLinks:   this.convertLinks(msg.body),
                type:            msg.type,
                status:          msg.status,
                timestamp:       msg.timestamp,
                files,
                hasFiles:        files.length > 0,
                isMedia,
                isLocation,
                locationName,
                locationAddress,
                locationMapUrl,
                mediaIcon:       mediaIconMap[mediaType]      || '📎',
                mediaTypeLabel:  mediaTypeLabelMap[mediaType] || mediaType,
                wrapClass:       'wa-msg-row ' + (isInbound ? 'wa-msg-row--in'  : 'wa-msg-row--out'),
                bubbleClass:     'wa-bubble '  + (isInbound ? 'wa-bubble--in'   : 'wa-bubble--out'),
                formattedTime,
                showStatus:      !isInbound,
                statusIcon:      statusIconMap[msg.status]  || '',
                statusClass:     statusClassMap[msg.status] || 'wa-status--pending'
           };
        });

        const result = [];
        let lastDateLabel = null;

        for (const msg of mapped) {
    console.log('MSG TIMESTAMP RAW:', msg.timestamp);
    const ts = msg.timestamp ? new Date(msg.timestamp) : null;
    console.log('MSG TIMESTAMP PARSED:', ts);
            if (ts) {
                const label = this.getDateLabel(ts);
                if (label !== lastDateLabel) {
                    result.push({ id: 'sep-' + label, isSeparator: true, dateLabel: label });
                    lastDateLabel = label;
                }
            }
            result.push(msg);
        }
        return result;
    }

   getDateLabel(date) {
    console.log('DATE SEPARATOR DEBUG:', date, date.toString(), date.getFullYear());
    const today     = new Date();
        const yesterday = new Date(today);
        yesterday.setDate(today.getDate() - 1);

        const sameDay = (a, b) =>
            a.getFullYear() === b.getFullYear() &&
            a.getMonth()    === b.getMonth()    &&
            a.getDate()     === b.getDate();

        if (sameDay(date, today))     return 'Today';
        if (sameDay(date, yesterday)) return 'Yesterday';

        return date.toLocaleDateString([], {
            day: '2-digit', month: 'short', year: 'numeric'
        });
    }

convertLinks(text) {
    if (!text) {
        return '';
    }

    // Step 1: Escape any raw HTML to prevent injection
    let safe = text
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;');

    // Step 2: Convert URLs to clickable links
    safe = safe.replace(
        /(https?:\/\/[^\s]+)/g,
        '<a href="$1" target="_blank">$1</a>'
    );

    // Step 3: Convert \n to <br> so line breaks show in chat
    safe = safe.replace(/\n/g, '<br/>');

    // Step 4: Preserve multiple spaces
    safe = safe.replace(/  /g, '&nbsp;&nbsp;');

    return safe;
}

    // ── Toast ─────────────────────────────────────────────────────────────────
    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}