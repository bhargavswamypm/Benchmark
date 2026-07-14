import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { getRecord } from 'lightning/uiRecordApi';
import getProductImages from '@salesforce/apex/ProductImageSlideshowController.getProductImages';
import { NavigationMixin } from 'lightning/navigation';

export default class ProductImageSlideshow extends NavigationMixin(LightningElement) {
    @api recordId; // Product record ID
    
    images = [];
    currentIndex = 0;
    isPlaying = true;
    intervalId;
    isLoading = true;
    error;
    noImagesFound = false;
    isFullScreenOpen = false;

    @wire(getRecord, { recordId: '$recordId', fields: ['Product2.Id'] })
    wiredProduct({ error, data }) {
        if (data) {
            this.loadImages();
        } else if (error) {
            this.error = 'Error loading product data';
            this.isLoading = false;
            this.showToast('Error', this.error, 'error');
        }
    }

    get currentImage() {
        return this.images.length > 0 ? this.images[this.currentIndex] : null;
    }

    get isImage() {
        if (!this.currentImage) return false;
        const ext = this.currentImage.fileExtension.toLowerCase();
        return ['png', 'jpg', 'jpeg', 'gif', 'bmp', 'svg'].includes(ext);
    }

    get hasImages() {
        return this.images.length > 0;
    }

    get playPauseIcon() {
        return this.isPlaying ? 'utility:pause' : 'utility:play';
    }

    get playPauseLabel() {
        return this.isPlaying ? 'Pause' : 'Play';
    }

    get currentPosition() {
        return this.images.length > 0 ? `${this.currentIndex + 1} / ${this.images.length}` : '0 / 0';
    }

    get hasPrevious() {
        return this.currentIndex > 0;
    }

    get hasNext() {
        return this.currentIndex < this.images.length - 1;
    }

    get disablePrevious() {
        return !this.hasPrevious;
    }

    get disableNext() {
        return !this.hasNext;
    }

    get formattedFileSize() {
        if (!this.currentImage || !this.currentImage.fileSize) return '0 KB';
        const bytes = this.currentImage.fileSize;
        if (bytes === 0) return '0 KB';
        const k = 1024;
        const sizes = ['B', 'KB', 'MB', 'GB'];
        const i = Math.floor(Math.log(bytes) / Math.log(k));
        return Math.round((bytes / Math.pow(k, i)) * 100) / 100 + ' ' + sizes[i];
    }

    connectedCallback() {
        document.addEventListener('keydown', this.handleKeydown.bind(this));
    }

    disconnectedCallback() {
        this.stopSlideshow();
        document.removeEventListener('keydown', this.handleKeydown.bind(this));
    }

    loadImages() {
        if (!this.recordId) {
            this.isLoading = false;
            return;
        }

        getProductImages({ productId: this.recordId })
            .then(data => {
                this.images = data.map((img, index) => ({
                    ...img,
                    dotClass: index === this.currentIndex ? 'dot active' : 'dot'
                }));
                
                if (this.images.length === 0) {
                    this.noImagesFound = true;
                }
                
                this.isLoading = false;
                this.error = undefined;
                
                if (this.images.length > 0 && this.isPlaying) {
                    this.startSlideshow();
                }
            })
            .catch(error => {
                this.error = error.body?.message || 'Error loading images';
                this.isLoading = false;
                this.showToast('Error', this.error, 'error');
            });
    }

    startSlideshow() {
        if (this.intervalId) {
            clearInterval(this.intervalId);
        }
        
        if (this.images.length <= 1) {
            return; // Don't auto-play if only one image
        }
        
        this.intervalId = setInterval(() => {
            if (this.currentIndex < this.images.length - 1) {
                this.currentIndex++;
            } else {
                this.currentIndex = 0;
            }
            this.updateDotClasses();
        }, 5000);
    }

    stopSlideshow() {
        if (this.intervalId) {
            clearInterval(this.intervalId);
            this.intervalId = null;
        }
    }

    handlePlayPause() {
        this.isPlaying = !this.isPlaying;
        
        if (this.isPlaying) {
            this.startSlideshow();
        } else {
            this.stopSlideshow();
        }
    }

    handlePrevious() {
        if (this.currentIndex > 0) {
            this.currentIndex--;
            this.updateDotClasses();
            this.resetSlideshow();
        }
    }

    handleNext() {
        if (this.currentIndex < this.images.length - 1) {
            this.currentIndex++;
        } else {
            this.currentIndex = 0;
        }
        this.updateDotClasses();
        this.resetSlideshow();
    }

    resetSlideshow() {
        if (this.isPlaying) {
            this.stopSlideshow();
            this.startSlideshow();
        }
    }

    handleImageClick() {
        if (this.currentImage) {
            this.isFullScreenOpen = true;
        }
    }

    closeFullScreen() {
        this.isFullScreenOpen = false;
    }

    handleKeydown(event) {
        if (!this.isFullScreenOpen) return;
        
        switch(event.key) {
            case 'Escape':
                this.closeFullScreen();
                break;
            case 'ArrowLeft':
                event.preventDefault();
                this.handleFullScreenPrevious();
                break;
            case 'ArrowRight':
                event.preventDefault();
                this.handleFullScreenNext();
                break;
            case ' ':
                event.preventDefault();
                this.handlePlayPause();
                break;
        }
    }

    handleFullScreenPrevious() {
        if (this.currentIndex > 0) {
            this.currentIndex--;
            this.updateDotClasses();
            this.resetSlideshow();
        }
    }

    handleFullScreenNext() {
        if (this.currentIndex < this.images.length - 1) {
            this.currentIndex++;
        } else {
            this.currentIndex = 0;
        }
        this.updateDotClasses();
        this.resetSlideshow();
    }

    handleModalBackgroundClick(event) {
        // Close only if clicking on the background, not the modal content
        if (event.target.classList.contains('fullscreen-modal-overlay')) {
            this.closeFullScreen();
        }
    }

    handleDotClick(event) {
        const index = parseInt(event.target.dataset.index, 10);
        if (index !== undefined && index !== this.currentIndex) {
            this.currentIndex = index;
            this.updateDotClasses();
            this.resetSlideshow();
        }
    }

    updateDotClasses() {
        this.images = this.images.map((img, index) => ({
            ...img,
            dotClass: index === this.currentIndex ? 'dot active' : 'dot'
        }));
    }

    handleDownload() {
        if (this.currentImage) {
            window.open(this.currentImage.downloadUrl, '_blank');
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({
                title: title,
                message: message,
                variant: variant
            })
        );
    }
}