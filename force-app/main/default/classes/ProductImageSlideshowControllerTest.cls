@IsTest
private class ProductImageSlideshowControllerTest {

    @TestSetup
    static void createData() {

        Product2 prod = new Product2(
            Name = 'Test Product',
            IsActive = true
        );
        insert prod;

        // Create Attachment
        Attachment att = new Attachment(
            Name = 'TestImage.jpg',
            ParentId = prod.Id,
            Body = Blob.valueOf('Test Image Content'),
            ContentType = 'image/jpeg'
        );
        insert att;

        // Create Salesforce File
        ContentVersion cv = new ContentVersion(
            Title = 'SamplePNG',
            PathOnClient = 'SamplePNG.png',
            VersionData = Blob.valueOf('PNG File Content')
        );
        insert cv;

        ContentVersion insertedCV = [
            SELECT Id, ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ];

        ContentDocumentLink cdl = new ContentDocumentLink(
            LinkedEntityId = prod.Id,
            ContentDocumentId = insertedCV.ContentDocumentId,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
        insert cdl;
    }

    @IsTest
    static void testGetProductImages_WithData() {

        Product2 prod = [
            SELECT Id
            FROM Product2
            LIMIT 1
        ];

        Test.startTest();

        List<ProductImageSlideshowController.DocumentWrapper> results =
            ProductImageSlideshowController.getProductImages(prod.Id);

        Test.stopTest();

        System.assertNotEquals(null, results);
        System.assertEquals(2, results.size());

        Boolean foundAttachment = false;
        Boolean foundFile = false;

        for(ProductImageSlideshowController.DocumentWrapper doc : results) {

            System.assertNotEquals(null, doc.documentId);
            System.assertNotEquals(null, doc.title);
            System.assertNotEquals(null, doc.downloadUrl);

            if(doc.isAttachment) {
                foundAttachment = true;

                System.assertEquals('JPEG', doc.fileType);
                System.assert(
                    doc.downloadUrl.contains('/attachment/download/')
                );
            }
            else {
                foundFile = true;

                System.assert(
                    doc.downloadUrl.contains('/document/download/')
                );
            }
        }

        System.assert(foundAttachment,
            'Attachment record should be returned');

        System.assert(foundFile,
            'ContentDocument record should be returned');
    }

    @IsTest
    static void testGetProductImages_BlankId() {

        Test.startTest();

        List<ProductImageSlideshowController.DocumentWrapper> results =
            ProductImageSlideshowController.getProductImages(null);

        Test.stopTest();

        System.assertEquals(0, results.size());
    }

    @IsTest
    static void testDocumentWrapper_PDFBranch() {

        ProductImageSlideshowController.DocumentWrapper wrapper =
            new ProductImageSlideshowController.DocumentWrapper(
                '12345',
                'Test PDF',
                'application/pdf',
                1000,
                'pdf',
                true
            );

        System.assertEquals('PDF', wrapper.fileType);
        System.assertEquals(
            '/sfc/servlet.shepherd/attachment/download/12345',
            wrapper.downloadUrl
        );
    }

    @IsTest
    static void testDocumentWrapper_GIFBranch() {

        ProductImageSlideshowController.DocumentWrapper wrapper =
            new ProductImageSlideshowController.DocumentWrapper(
                '67890',
                'Test GIF',
                'image/gif',
                2000,
                'gif',
                false
            );

        System.assertEquals('GIF', wrapper.fileType);
        System.assertEquals(
            '/sfc/servlet.shepherd/document/download/67890',
            wrapper.downloadUrl
        );
    }

    @IsTest
    static void testDocumentWrapper_SVGBranch() {

        ProductImageSlideshowController.DocumentWrapper wrapper =
            new ProductImageSlideshowController.DocumentWrapper(
                '11111',
                'Test SVG',
                'image/svg+xml',
                3000,
                'svg',
                false
            );

        System.assertEquals('SVG', wrapper.fileType);
    }

    @IsTest
    static void testDocumentWrapper_UnknownExtension() {

        ProductImageSlideshowController.DocumentWrapper wrapper =
            new ProductImageSlideshowController.DocumentWrapper(
                '22222',
                'Test XYZ',
                'application/octet-stream',
                500,
                'xyz',
                false
            );

        System.assertEquals('XYZ', wrapper.fileType);
    }
}