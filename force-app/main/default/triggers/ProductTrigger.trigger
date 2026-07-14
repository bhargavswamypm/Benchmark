trigger ProductTrigger on Product2 (
    after insert,
    after update
) {

    if(Trigger.isAfter){

        if(Trigger.isInsert){
            PriceBookEntryService.handleInsert(Trigger.new);
        }

        if(Trigger.isUpdate){
            PriceBookEntryService.handleUpdate(
                Trigger.new,
                Trigger.oldMap
            );
        }
    }
}