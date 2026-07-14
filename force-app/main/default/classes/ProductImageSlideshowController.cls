/**
 * Author      : Bhargav
 * Description : Backend controller for the Product Image Slideshow component.
 * Retrieves product images from Attachments and Files, prepares image details,
 * and returns them for display in the slideshow.
 */
public with sharing class ProductImageSlideshowController {
    
    @AuraEnabled(cacheable=true)
    public static List<DocumentWrapper> getProductImages(String productId) {
        List<DocumentWrapper> images = new List<DocumentWrapper>();
        
        if (String.isBlank(productId)) {
            return images;
        }
        
        // Query Attachments linked to Product
        List<Attachment> attachments = [
            SELECT Id, Name, ContentType, BodyLength, ParentId
            FROM Attachment
            WHERE ParentId = :productId
            AND ContentType IN ('image/png', 'image/jpeg', 'image/jpg', 'image/gif', 'image/bmp', 'image/svg+xml')
            ORDER BY CreatedDate DESC
            LIMIT 100
        ];
        
        // Query ContentDocumentLink for Notes attached to Product
        List<ContentDocumentLink> contentLinks = [
            SELECT ContentDocumentId, ContentDocument.Title, ContentDocument.FileType, ContentDocument.ContentSize
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :productId
            AND ContentDocument.FileType IN ('png', 'jpg', 'jpeg', 'gif', 'bmp', 'svg')
            ORDER BY SystemModstamp DESC
            LIMIT 100
        ];
        
        // Process Attachments
        for (Attachment att : attachments) {
            images.add(new DocumentWrapper(
                att.Id,
                att.Name,
                att.ContentType,
                att.BodyLength,
                getFileExtension(att.Name),
                true
            ));
        }
        
        // Process ContentDocumentLinks (Notes)
        for (ContentDocumentLink cdl : contentLinks) {
            images.add(new DocumentWrapper(
                cdl.ContentDocumentId,
                cdl.ContentDocument.Title,
                'image/' + cdl.ContentDocument.FileType.toLowerCase(),
                cdl.ContentDocument.ContentSize,
                cdl.ContentDocument.FileType.toLowerCase(),
                false
            ));
        }
        
        return images;
    }
    
    private static String getFileExtension(String fileName) {
        if (String.isBlank(fileName) || !fileName.contains('.')) {
            return '';
        }
        return fileName.substringAfterLast('.').toLowerCase();
    }
    
    public class DocumentWrapper {
        @AuraEnabled
        public String documentId { get; set; }
        
        @AuraEnabled
        public String title { get; set; }
        
        @AuraEnabled
        public String contentType { get; set; }
        
        @AuraEnabled
        public Long fileSize { get; set; }
        
        @AuraEnabled
        public String fileExtension { get; set; }
        
        @AuraEnabled
        public String fileType { get; set; }
        
        @AuraEnabled
        public String downloadUrl { get; set; }
        
        @AuraEnabled
        public Boolean isAttachment { get; set; }
        
        public DocumentWrapper(
            String docId,
            String docTitle,
            String docContentType,
            Long docSize,
            String docExtension,
            Boolean isAtt
        ) {
            this.documentId = docId;
            this.title = docTitle;
            this.contentType = docContentType;
            this.fileSize = docSize;
            this.fileExtension = docExtension;
            this.isAttachment = isAtt;
            
            // Determine file type display
            if (docExtension.equalsIgnoreCase('pdf')) {
                this.fileType = 'PDF';
            } else if (docExtension.equalsIgnoreCase('png')) {
                this.fileType = 'PNG';
            } else if (docExtension.equalsIgnoreCase('jpg') || docExtension.equalsIgnoreCase('jpeg')) {
                this.fileType = 'JPEG';
            } else if (docExtension.equalsIgnoreCase('gif')) {
                this.fileType = 'GIF';
            } else if (docExtension.equalsIgnoreCase('svg')) {
                this.fileType = 'SVG';
            } else {
                this.fileType = docExtension.toUpperCase();
            }
            
            // Generate download URL based on document type
            if (isAtt) {
                this.downloadUrl = '/sfc/servlet.shepherd/attachment/download/' + docId;
            } else {
                this.downloadUrl = '/sfc/servlet.shepherd/document/download/' + docId;
            }
        }
    }
}