@IsTest
private class ACI_EmailCompanion_Manager_Test {
    @TestSetup static void setupData() {
        insert new CO_Brands__c(Name='Companion Test',T_Brand_Key__c='companion_test',C_Status__c='Active',C_Is_Default__c=true);
        CO_Categories__c category=new CO_Categories__c(Name='Companion category',T_Category_Key__c='companion_category');insert category;
        List<CO_Blocks__c> blocks=new List<CO_Blocks__c>();
        for(String key:new List<String>{'enabled','disabled','draft','landing','restricted'}) blocks.add(new CO_Blocks__c(
            Name=key,T_Block_Key__c=key,C_Category__c=category.Id,C_Status__c=key=='draft'?'Draft':'Active',
            C_Agentforce_Enabled__c=key!='disabled',C_Channel_Availability__c=key=='landing'?'Landing':'Both',
            C_Brand_Availability__c=key=='restricted'?'Selected':'All',T_Selected_Brand_Keys__c=key=='restricted'?'another_brand':null,
            C_Html_Template__c='<p>{{field.title}}</p><p>{{field.detail}}</p>',
            T_Field_Definitions_JSON__c='[{"key":"title","label":"Title","type":"Text","required":true},{"key":"detail","label":"Detail","type":"Text"}]'));
        insert blocks;
        save(new List<Object>{block('first','enabled'),block('disabled-id','disabled')},'first');
    }
    static Map<String,Object> block(String idValue,String key) {
        return new Map<String,Object>{'blockId'=>idValue,'sectionKey'=>key,'label'=>key,'brandKey'=>'companion_test','fields'=>new Map<String,Object>{'title'=>'Original','detail'=>'Retained'}};
    }
    static void save(List<Object> placed,String selected) {
        ACI_EmailCompanion_Controller.saveSession(JSON.serialize(new Map<String,Object>{'contentId'=>'test-content','contentName'=>'Fictitious test email','channel'=>'Email','brandKey'=>'companion_test','placedBlocks'=>placed,'selectedBlockId'=>selected,'isOpen'=>true}));
    }
    static ACI_EmailCompanion_AddBlock.Request add(String key,String jsonText) {
        ACI_EmailCompanion_AddBlock.Request request=new ACI_EmailCompanion_AddBlock.Request();request.blockKey=key;request.fieldsJson=jsonText;return request;
    }
    @IsTest static void contextAndCatalog() {
        ACI_EmailCompanion_GetContext.Result context=ACI_EmailCompanion_GetContext.run(new List<ACI_EmailCompanion_GetContext.Request>{new ACI_EmailCompanion_GetContext.Request()})[0];
        Assert.areEqual('SUCCESS',context.status);Assert.isTrue(context.isEditorOpen);Assert.areEqual('test-content',context.contentId);
        List<Object> placed=(List<Object>)JSON.deserializeUntyped(context.placedBlocksJson);
        Assert.areEqual(true,((Map<String,Object>)placed[0]).get('agentforceEditable'));Assert.areEqual(false,((Map<String,Object>)placed[1]).get('agentforceEditable'));
        ACI_EmailCompanion_ListBlocks.Result catalog=ACI_EmailCompanion_ListBlocks.run(new List<ACI_EmailCompanion_ListBlocks.Request>{new ACI_EmailCompanion_ListBlocks.Request()})[0];
        Assert.areEqual('SUCCESS',catalog.status);Assert.isTrue(catalog.blocksJson.contains('enabled'));Assert.isFalse(catalog.blocksJson.contains('disabled'));Assert.isFalse(catalog.blocksJson.contains('restricted'));Assert.isFalse(catalog.blocksJson.contains('landing'));
        ACI_EmailCompanion_Controller.closeSession();
        context=ACI_EmailCompanion_GetContext.run(new List<ACI_EmailCompanion_GetContext.Request>{new ACI_EmailCompanion_GetContext.Request()})[0];
        Assert.areEqual('NEEDS_CONTENT',context.status);Assert.isFalse(context.isEditorOpen);
        Assert.areEqual('NEEDS_CONTENT',ACI_EmailCompanion_AddBlock.run(new List<ACI_EmailCompanion_AddBlock.Request>{add('enabled','{"title":"Hi"}')})[0].status);
    }
    @IsTest static void updateMergesAndDeleteGates() {
        ACI_EmailCompanion_UpdateBlock.Request request=new ACI_EmailCompanion_UpdateBlock.Request();request.fieldsJson='{"title":"Changed"}';
        ACI_EmailCompanion_UpdateBlock.Result result=ACI_EmailCompanion_UpdateBlock.run(new List<ACI_EmailCompanion_UpdateBlock.Request>{request})[0];
        Assert.areEqual('QUEUED',result.status,result.message);Assert.areEqual('first',result.blockId);
        CO_Email_Companion_Commands__c row=[SELECT T_Payload__c FROM CO_Email_Companion_Commands__c LIMIT 1];
        Assert.isTrue(row.T_Payload__c.contains('Retained'));Assert.isTrue(row.T_Payload__c.contains('Changed'));
        ACI_EmailCompanion_DeleteBlock.Request deletion=new ACI_EmailCompanion_DeleteBlock.Request();deletion.blockId='disabled-id';
        Assert.areEqual('ERROR',ACI_EmailCompanion_DeleteBlock.run(new List<ACI_EmailCompanion_DeleteBlock.Request>{deletion})[0].status);
        deletion.blockId='first';Assert.areEqual('QUEUED',ACI_EmailCompanion_DeleteBlock.run(new List<ACI_EmailCompanion_DeleteBlock.Request>{deletion})[0].status);
        save(new List<Object>{block('first','enabled'),block('second','enabled')},null);request.blockId=null;
        result=ACI_EmailCompanion_UpdateBlock.run(new List<ACI_EmailCompanion_UpdateBlock.Request>{request})[0];Assert.areEqual('ERROR',result.status);Assert.isTrue(result.message.contains('candidate'));
        save(new List<Object>{block('first','enabled'),block('disabled-id','disabled')},null);
        Assert.areEqual('QUEUED',ACI_EmailCompanion_UpdateBlock.run(new List<ACI_EmailCompanion_UpdateBlock.Request>{request})[0].status);
        request.blockId='missing';Assert.areEqual('ERROR',ACI_EmailCompanion_UpdateBlock.run(new List<ACI_EmailCompanion_UpdateBlock.Request>{request})[0].status);
    }
    @IsTest static void rejectInvalidInputsAndEligibility() {
        List<ACI_EmailCompanion_AddBlock.Request> requests=new List<ACI_EmailCompanion_AddBlock.Request>();
        for(String key:new List<String>{'disabled','draft','landing','restricted','missing'})requests.add(add(key,'{"title":"Hello"}'));
        requests.add(add('enabled','{}'));requests.add(add('enabled','[]'));requests.add(add('enabled','broken'));requests.add(null);
        ACI_EmailCompanion_AddBlock.Request invalidBrand=add('enabled','{"title":"Hello"}');invalidBrand.brandKey='missing';requests.add(invalidBrand);
        for(ACI_EmailCompanion_AddBlock.Result result:ACI_EmailCompanion_AddBlock.run(requests))Assert.areEqual('ERROR',result.status,result.message);
        Assert.areEqual(0,[SELECT COUNT() FROM CO_Email_Companion_Commands__c]);
        ACI_EmailCompanion_FindContent.Request find=new ACI_EmailCompanion_FindContent.Request();
        Assert.areEqual('ERROR',ACI_EmailCompanion_FindContent.run(new List<ACI_EmailCompanion_FindContent.Request>{find})[0].status);
        find.searchText='Fictitious unlikely matching content';
        ACI_EmailCompanion_FindContent.Result found=ACI_EmailCompanion_FindContent.run(new List<ACI_EmailCompanion_FindContent.Request>{find})[0];
        Assert.areEqual('SUCCESS',found.status,found.message);Assert.areEqual('[]',found.contentsJson);
    }
    @IsTest static void bulkAddUsesConstantQueriesAndDml() {
        List<ACI_EmailCompanion_AddBlock.Request> requests=new List<ACI_EmailCompanion_AddBlock.Request>();
        for(Integer i=0;i<251;i++)requests.add(add('enabled','{"title":"Block '+i+'"}'));
        Test.startTest();Integer beforeQueries=Limits.getQueries(),beforeDml=Limits.getDmlStatements();
        List<ACI_EmailCompanion_AddBlock.Result> results=ACI_EmailCompanion_AddBlock.run(requests);
        Assert.isTrue(Limits.getQueries()-beforeQueries<=4,'Queries must not increase per rendered block.');Assert.isTrue(Limits.getDmlStatements()-beforeDml<=2);
        Test.stopTest();Assert.areEqual(251,results.size());
        Set<String> ids=new Set<String>();for(ACI_EmailCompanion_AddBlock.Result result:results){Assert.areEqual('QUEUED',result.status,result.message);ids.add(result.blockId);}
        Assert.areEqual(251,ids.size());Assert.areEqual(251,[SELECT COUNT() FROM CO_Email_Companion_Commands__c]);
    }
    @IsTest static void staleSessionAndLandingCatalog() {
        CO_Email_Companion_Sessions__c current=[SELECT Id FROM CO_Email_Companion_Sessions__c LIMIT 1];current.T_Last_Seen__c=System.now().addMinutes(-31);update current;
        Assert.isFalse(ACI_EmailCompanion_Manager.fresh(ACI_EmailCompanion_Manager.session()));
        Assert.areEqual('NEEDS_CONTENT',ACI_EmailCompanion_DeleteBlock.run(new List<ACI_EmailCompanion_DeleteBlock.Request>{new ACI_EmailCompanion_DeleteBlock.Request()})[0].status);
        ACI_EmailCompanion_ListBlocks.Request request=new ACI_EmailCompanion_ListBlocks.Request();request.channel='Landing';request.brandKey='companion_test';
        Assert.isTrue(ACI_EmailCompanion_ListBlocks.run(new List<ACI_EmailCompanion_ListBlocks.Request>{request})[0].blocksJson.contains('landing'));
        Assert.areEqual(0,ACI_EmailCompanion_AddBlock.run(null).size());
    }
    @IsTest static void repeatedMutationDoesNotOverwriteFirst() {
        ACI_EmailCompanion_UpdateBlock.Request first=new ACI_EmailCompanion_UpdateBlock.Request();first.fieldsJson='{"title":"First"}';
        ACI_EmailCompanion_UpdateBlock.Request second=new ACI_EmailCompanion_UpdateBlock.Request();second.fieldsJson='{"detail":"Second"}';
        List<ACI_EmailCompanion_UpdateBlock.Result> results=ACI_EmailCompanion_UpdateBlock.run(new List<ACI_EmailCompanion_UpdateBlock.Request>{first,second});
        Assert.areEqual('QUEUED',results[0].status,results[0].message);Assert.areEqual('ERROR',results[1].status);Assert.isTrue(results[1].message.contains('one change'));
        Assert.areEqual(1,[SELECT COUNT() FROM CO_Email_Companion_Commands__c]);
    }
}