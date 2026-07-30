import { LightningElement, api, track,wire } from 'lwc';
import { CurrentPageReference, NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
 
 
import getConfiguration from '@salesforce/apex/ProductChecklistController.getConfiguration';
import saveConfiguration from '@salesforce/apex/ProductChecklistController.saveConfiguration';
 
export default class ProductChecklistBuilder extends NavigationMixin(LightningElement) {
 
//    @api recordId;
 
    @track categories = [];
    @track productName;
 
    loading = false;
 
    hasChanges = false;
 
    searchKey = '';
 
    activeSections = [];
 
    draggedDocumentId;
    draggedBucket;
    draggedCategory;
 
_recordId;
 
@api
set recordId(value) {
    this._recordId = value;
 
    if (value) {
        this.loadConfiguration();
    }
}
 
@wire(CurrentPageReference)
getPageRef(pageRef) {
    const productId = pageRef?.state?.c__productId;
 
    if (productId && productId !== this._recordId) {
        this.recordId = productId;
    }
}
 
get recordId() {
    return this._recordId;
}
 
    async loadConfiguration() {
 
 
        this.loading = true;
 
        try {
 
            const response =
                await getConfiguration({
                    productId: this.recordId
                });
 
                console.log(JSON.stringify(response, null, 2));
 
            this.categories =
                this.prepareCategories(
                    response.categories || []
                );
                this.productName = response.productName;
 
 
            this.activeSections =
                this.categories.map(
                    category => category.categoryName
                );
 
        }
        catch(error){
 
            this.showToast(
                'Error',
                this.getError(error),
                'error'
            );
 
        }
        finally{
 
            this.loading = false;
 
        }
 
    }
 
    prepareCategories(categories){
 
        return categories.map(category=>{
 
            return{
 
                ...category,
 
                buckets:
                    category.buckets.map(bucket=>{
 
                        return{
 
                            ...bucket,
 
                            bucketKey:
                                this.getBucketKey(bucket),
 
                            title:
                                this.getBucketTitle(bucket),
 
                            showAddButton:
                                bucket.bucketType==='ANY_ONE'
 
                                &&
 
                                bucket.groupNumber===1,
 
                            showDeleteButton:
                                bucket.bucketType==='ANY_ONE'
 
                                &&
 
                                bucket.groupNumber>1
 
                        };
 
                    })
 
            };
 
        });
 
    }
 
    getBucketKey(bucket){
 
        return `${bucket.bucketType}_${bucket.groupNumber}`;
 
    }
 
    getBucketTitle(bucket){
 
        switch(bucket.bucketType){
 
            case 'AVAILABLE':
                return 'Available';
 
            case 'MANDATORY':
                return 'Mandatory';
 
            case 'OPTIONAL':
                return 'Optional';
 
            case 'ANY_ONE':
                return bucket.groupNumber===1
                    ? 'Choose Any One'
                    : `Choose Any One (${bucket.groupNumber})`;
 
            default:
                return bucket.bucketType;
 
        }
 
    }
 
    //-------------------------------------------------------
    // Search
    //-------------------------------------------------------
 
    handleSearch(event){
 
this.searchKey =
    (event.target.value || '')
        .toLowerCase();
 
    }
 
    get filteredCategories(){
 
        if(!this.searchKey){
 
            return this.categories;
 
        }
 
        return this.categories
            .map(category=>{
 
                const buckets =
                    category.buckets
                    .map(bucket=>{
 
                        const docs =
                            bucket.documents.filter(doc=>
 
                                doc.documentName
                                .toLowerCase()
                                .includes(this.searchKey)
 
                            );
 
                        return{
 
                            ...bucket,
 
                            documents:docs
 
                        };
 
                    });
 
                const hasRecords =
                    buckets.some(
                        bucket=>bucket.documents.length>0
                    );
 
                return hasRecords
 
                    ? {
 
                        ...category,
 
                        buckets
 
                    }
 
                    : null;
 
            })
            .filter(category=>category);
 
    }
 
    //-------------------------------------------------------
    // Buttons
    //-------------------------------------------------------
 
   handleCancel(){

    console.log('CANCEL BUTTON CLICKED');

    console.log('Product Id = ', this.recordId);

    this.navigateToProduct();
}
 
    get saveDisabled(){
 
    return !this.hasChanges;
 
}
 
async handleSave() {
 
    try {
 
        this.loading = true;
 
        this.removeEmptyGroups();
 
 
const payload = this.buildSavePayload();
 
console.log('Payload');
console.log(JSON.stringify(payload, null, 2));
 
        await saveConfiguration({
 
            productId: this.recordId,
 
            selections: payload
 
        });
 
 
 
await this.loadConfiguration();
 
this.hasChanges=false;
 
        this.showToast(
            'Success',
            'Checklist configuration saved successfully.',
            'success'
        );
 
        this.navigateToProduct();
 
    }
    catch(error){
 
        this.showToast(
            'Error',
            this.getError(error),
            'error'
        );
 
    }
    finally{
 
        this.loading = false;
 
    }
 
}
 
buildSavePayload() {
 
    const payload = [];
 
    this.categories.forEach(category => {
 
        category.buckets.forEach(bucket => {
 
            // Skip Available bucket
            if (bucket.bucketType === 'AVAILABLE') {
                return;
            }
 
            let position = 1;
 
            bucket.documents.forEach(document => {
 
                payload.push({
                    documentId: document.documentId,
                    bucketType: bucket.bucketType,
                    groupNumber: bucket.groupNumber,
                    position: position++
                });
 
            });
 
        });
 
    });
 
    return payload;
}
 
removeEmptyGroups(){
 
    this.categories.forEach(category=>{
 
        category.buckets =
            category.buckets.filter(bucket=>{
 
                if(bucket.bucketType!=='ANY_ONE'){
 
                    return true;
 
                }
 
                return bucket.documents.length>0
                    || bucket.groupNumber===1;
 
            });
 
    });
 
}
 
    handleDragStart(event){
 
    this.draggedDocumentId =
        event.currentTarget.dataset.documentId;
 
    this.draggedBucket =
        event.currentTarget.dataset.bucket;
 
    this.draggedCategory =
        event.currentTarget.dataset.category;
 
}
 
handleDragOver(event){
 
    event.preventDefault();
 
}
 
handleDragEnter(event){
 
    event.currentTarget.classList.add(
        'pcb-dropzone-active'
    );
 
}
 
handleDragLeave(event){
 
    event.currentTarget.classList.remove(
        'pcb-dropzone-active'
    );
 
}
 
handleDrop(event){
 
    event.preventDefault();
 
    event.currentTarget.classList.remove(
        'pcb-dropzone-active'
    );
 
    const targetBucket =
        event.currentTarget.dataset.bucket;
 
    const targetCategory =
        event.currentTarget.dataset.category;
 
    this.moveDocument(
 
        this.draggedDocumentId,
 
        this.draggedCategory,
 
        this.draggedBucket,
 
        targetCategory,
 
        targetBucket
 
    );
 
}
 
moveDocument(
 
    documentId,
 
    sourceCategory,
 
    sourceBucket,
 
    targetCategory,
 
    targetBucket
 
){
 
    if(
    sourceCategory===targetCategory &&
    sourceBucket===targetBucket
){
    return;
}
 
    const categories =
        JSON.parse(JSON.stringify(this.categories));
 
    let movingDocument;
 
    /*
     * Remove
     */
 
    categories.forEach(category=>{
 
        category.buckets.forEach(bucket=>{
 
            if(bucket.bucketKey===sourceBucket &&
               category.categoryName===sourceCategory){
 
                const index =
                    bucket.documents.findIndex(
 
                        doc=>doc.documentId===documentId
 
                    );
 
                if(index>-1){
 
                    movingDocument =
                        bucket.documents.splice(index,1)[0];
 
                }
 
            }
 
        });
 
    });
 
    if(!movingDocument){
 
        return;
 
    }
 
    /*
     * Add
     */
 
    categories.forEach(category=>{
 
        if(category.categoryName!==targetCategory){
 
            return;
 
        }
 
        category.buckets.forEach(bucket=>{
 
            if(bucket.bucketKey===targetBucket){
 
                bucket.documents.push(
                    movingDocument
                );
 
            }
 
        });
 
    });
 
    this.categories = categories;
    this.hasChanges = true;
 
}
 
handleAddGroup(event){
 
    const categoryName =
        event.currentTarget.dataset.category;
 
    const categories =
        JSON.parse(JSON.stringify(this.categories));
 
    categories.forEach(category=>{
 
        if(category.categoryName!==categoryName){
 
            return;
 
        }
 
        let maxGroup = 1;
 
        category.buckets.forEach(bucket=>{
 
            if(bucket.bucketType==='ANY_ONE'){
 
                maxGroup =
                    Math.max(
                        maxGroup,
                        bucket.groupNumber
                    );
 
            }
 
        });
 
        const nextGroup =
            maxGroup+1;
 
        category.buckets.splice(
 
            category.buckets.length-1,
 
            0,
 
            {
 
                bucketType:'ANY_ONE',
 
                bucketKey:`ANY_ONE_${nextGroup}`,
 
                groupNumber:nextGroup,
 
                title:`Choose Any One (${nextGroup})`,
 
                documents:[],
 
                showAddButton:false,
 
                showDeleteButton:true
 
            }
 
        );
 
    });
 
    this.categories = categories;
    this.hasChanges = true;
}
 
handleDeleteGroup(event){
 
    const categoryName =
        event.currentTarget.dataset.category;
 
    const bucketKey =
        event.currentTarget.dataset.bucket;
 
    const categories =
        JSON.parse(JSON.stringify(this.categories));
 
    categories.forEach(category=>{
 
        if(category.categoryName!==categoryName){
 
            return;
 
        }
 
        const bucketIndex =
            category.buckets.findIndex(
                bucket=>bucket.bucketKey===bucketKey
            );
 
        if(bucketIndex===-1){
 
            return;
 
        }
 
        const bucketToRemove =
            category.buckets[bucketIndex];
 
        // Send any documents in this group back to Available
        // so they are not lost, they just become unassigned again.
        if(bucketToRemove.documents.length){
 
            const availableBucket =
                category.buckets.find(
                    bucket=>bucket.bucketType==='AVAILABLE'
                );
 
            if(availableBucket){
 
                availableBucket.documents.push(
                    ...bucketToRemove.documents
                );
 
            }
 
        }
 
        category.buckets.splice(bucketIndex,1);
 
    });
 
    this.categories = categories;
    this.hasChanges = true;
 
}
    //-------------------------------------------------------
    // Helpers
    //-------------------------------------------------------
 navigateToProduct() {

    this[NavigationMixin.Navigate]({
        type: 'standard__recordPage',
        attributes: {
            recordId: this.recordId,
            objectApiName: 'Product2',
            actionName: 'view'
        }
    });

}
testCancel(){

    console.log('TEST CANCEL WORKING');

    console.log('Record Id = ', this.recordId);

    this.navigateToProduct();

}
    showToast(title,message,variant){
 
        this.dispatchEvent(
 
            new ShowToastEvent({
 
                title,
                message,
                variant
 
            })
 
        );
 
    }
 
    getError(error){
 
        if(error?.body?.message){
 
            return error.body.message;
 
        }
 
        if(error?.message){
 
            return error.message;
 
        }
 
        return 'Unknown Error';
 
    }
 
}