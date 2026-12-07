/** User-scoped orchestration. Queries precede processing and queue DML follows processing. */
public with sharing class ACI_EmailCompanion_Manager {
    public class Input {
        public String blockKey, fieldsJson, brandKey, targetContentId, afterBlockId, blockId, channel, searchText, contextHint;
    }
    public class Output {
        public String status = 'ERROR';
        public String message, contentId, contentName, channel, brandKey, selectedBlockId, placedBlocksJson, blocksJson, contentsJson, blockId, correlationId;
        public Boolean isEditorOpen = false;
    }
    public class CompanionException extends Exception {}

    public static CO_Email_Companion_Sessions__c session() {
        String userKey = UserInfo.getUserId();
        List<CO_Email_Companion_Sessions__c> rows = [SELECT Id, OwnerId, C_Content_Id__c, C_Content_Name__c,
            C_Channel__c, C_Brand_Key__c, T_Blocks_JSON__c, T_Selected_Block_Id__c, T_Last_Seen__c, T_Is_Open__c
            FROM CO_Email_Companion_Sessions__c WHERE T_Session_Key__c = :userKey AND OwnerId = :userKey WITH USER_MODE LIMIT 1];
        return rows.isEmpty() ? null : rows[0];
    }
    public static Boolean fresh(CO_Email_Companion_Sessions__c s) {
        return s != null && s.T_Is_Open__c && !String.isBlank(s.C_Content_Id__c) && s.T_Last_Seen__c != null && s.T_Last_Seen__c >= System.now().addMinutes(-30);
    }
    public static String str(Object value) { return value == null ? null : String.valueOf(value); }
    public static Map<String,Object> mapJson(String value) {
        if (String.isBlank(value)) throw new CompanionException('fieldsJson must be a JSON object.');
        Object parsed = JSON.deserializeUntyped(value);
        if (!(parsed instanceof Map<String,Object>)) throw new CompanionException('Expected a JSON object.');
        return (Map<String,Object>)parsed;
    }
    private static List<Map<String,Object>> placed(CO_Email_Companion_Sessions__c s) {
        List<Map<String,Object>> result = new List<Map<String,Object>>();
        if (s == null || String.isBlank(s.T_Blocks_JSON__c)) return result;
        for (Object item : (List<Object>)JSON.deserializeUntyped(s.T_Blocks_JSON__c)) result.add((Map<String,Object>)item);
        return result;
    }
    public static Boolean eligible(CO_Blocks__c b, String channel, String brand) {
        if (b == null || !b.C_Agentforce_Enabled__c || b.C_Status__c != 'Active' ||
            (b.C_Channel_Availability__c != 'Both' && b.C_Channel_Availability__c != channel)) return false;
        if (b.C_Brand_Availability__c != 'Selected') return true;
        for (String key : (b.T_Selected_Brand_Keys__c == null ? '' : b.T_Selected_Brand_Keys__c).split(';')) {
            if (!String.isBlank(key) && key.trim() == brand) return true;
        }
        return false;
    }
    public static List<Output> execute(String operation, List<Input> inputs) {
        List<Output> outputs = new List<Output>();
        if (inputs == null || inputs.isEmpty()) return outputs;
        try {
            CO_Email_Companion_Sessions__c current = session();
            if (operation == 'CONTEXT' && !fresh(current)) {
                for(Input item:inputs){Output result=new Output();result.status='NEEDS_CONTENT';result.message='No email or landing page is open';outputs.add(result);}
                return outputs;
            }
            List<Map<String,Object>> placedBlocks = placed(current);
            Set<String> neededKeys=new Set<String>();
            for(Input item:inputs)if(item!=null && !String.isBlank(item.blockKey))neededKeys.add(item.blockKey);
            for(Map<String,Object> item:placedBlocks)neededKeys.add(str(item.get('sectionKey')));
            String projection='Id,Name,T_Block_Key__c,C_Status__c,C_Agentforce_Enabled__c,C_Channel_Availability__c,C_Brand_Availability__c,T_Selected_Brand_Keys__c';
            if(operation!='CONTEXT')projection+=',C_Category__c,C_Category__r.Name,C_Description__c,T_Field_Definitions_JSON__c,T_Default_Values_JSON__c';
            if(operation=='ADD_BLOCK' || operation=='UPDATE_BLOCK')projection+=',C_Html_Template__c,C_Preview_Template__c';
            String filter=operation=='LIST' ? 'C_Status__c = \'Active\' AND C_Agentforce_Enabled__c = true ORDER BY Name,Id LIMIT 201' : 'T_Block_Key__c IN :neededKeys';
            Map<String,CO_Blocks__c> blocks = new Map<String,CO_Blocks__c>();
            for(SObject row:Database.queryWithBinds('SELECT '+projection+' FROM CO_Blocks__c WHERE '+filter,new Map<String,Object>{'neededKeys'=>neededKeys},AccessLevel.USER_MODE)) {
                CO_Blocks__c b=(CO_Blocks__c)row;blocks.put(b.T_Block_Key__c,b);
            }
            Map<String,CO_Brands__c> brands = new Map<String,CO_Brands__c>();
            String defaultBrand;
            for (CO_Brands__c b : AsUgoContentGeneratorBrandRepository.listBrands(false)) {
                if (defaultBrand == null) defaultBrand = b.T_Brand_Key__c;
                brands.put(b.T_Brand_Key__c,b);
            }
            Set<String> targetKeys = new Set<String>();
            for (Input item : inputs) if (item != null && !String.isBlank(item.targetContentId)) targetKeys.add(item.targetContentId);
            Map<String,SObject> targets = contentByKeys(targetKeys);
            List<CO_Email_Companion_Commands__c> commands = new List<CO_Email_Companion_Commands__c>();
            List<Integer> queuedIndexes = new List<Integer>();
            Set<String> mutationTargets=new Set<String>();
            for (Input item : inputs) {
                Output result = new Output(); outputs.add(result);
                try {
                    if (item == null) throw new CompanionException('A request is required.');
                    String channel = String.isBlank(item.channel) ? (fresh(current) ? current.C_Channel__c : 'Email') : item.channel;
                    channel = AsUgoContentGeneratorBlockRepository.normalizeChannel(channel);
                    String brand = String.isBlank(item.brandKey) ? (fresh(current) && !String.isBlank(current.C_Brand_Key__c) ? current.C_Brand_Key__c : defaultBrand) : item.brandKey;
                    if (operation == 'CONTEXT') {
                        if (!fresh(current)) { result.status='NEEDS_CONTENT'; result.message='No email or landing page is open'; continue; }
                        result.isEditorOpen=true; result.contentId=current.C_Content_Id__c; result.contentName=current.C_Content_Name__c;
                        result.channel=current.C_Channel__c; result.brandKey=current.C_Brand_Key__c; result.selectedBlockId=current.T_Selected_Block_Id__c;
                        List<Map<String,Object>> annotated = new List<Map<String,Object>>();
                        for (Map<String,Object> p : placedBlocks) {
                            Map<String,Object> copy = p.clone(); String placedBrand = String.isBlank(str(p.get('brandKey'))) ? brand : str(p.get('brandKey'));
                            copy.put('agentforceEditable',brands.containsKey(placedBrand) && eligible(blocks.get(str(p.get('sectionKey'))),channel,placedBrand)); annotated.add(copy);
                        }
                        result.placedBlocksJson=JSON.serialize(annotated); result.status='SUCCESS'; result.message='Editor context loaded.'; continue;
                    }
                    if (!brands.containsKey(brand)) throw new CompanionException('No active matching brand is available.');
                    if (operation == 'LIST') {
                        List<Object> summaries=new List<Object>();
                        for (CO_Blocks__c b : blocks.values()) if (eligible(b,channel,brand) && summaries.size()<50) {
                            List<Object> fields=new List<Object>();
                            Map<String,Object> defaults=AsUgoContentGeneratorValidationService.parseJsonMap(b.T_Default_Values_JSON__c);
                            for (AsUgoContentGeneratorDTOs.FieldDefinition f : AsUgoContentGeneratorBlockRepository.parseFieldDefinitions(b.T_Field_Definitions_JSON__c))
                                fields.add(new Map<String,Object>{'key'=>f.fieldKey,'label'=>f.label,'type'=>f.fieldType,'required'=>f.required,'options'=>f.picklistValuesJson,'default'=>defaults.containsKey(f.fieldKey) ? defaults.get(f.fieldKey) : f.defaultValue});
                            summaries.add(new Map<String,Object>{'blockKey'=>b.T_Block_Key__c,'name'=>b.Name,'category'=>b.C_Category__r == null ? null : b.C_Category__r.Name,'description'=>b.C_Description__c,'fields'=>fields});
                        }
                        result.blocksJson=JSON.serialize(summaries); result.status='SUCCESS'; result.message=(summaries.size()==50 || blocks.size()==201) ? 'Catalog limited to 50 compatible blocks from the first 201 active Agentforce blocks.' : 'Available blocks loaded.'; continue;
                    }
                    String targetId=fresh(current) ? current.C_Content_Id__c : null;
                    if (operation == 'ADD_BLOCK' && !fresh(current) && !String.isBlank(item.targetContentId)) {
                        SObject target=targets.get(item.targetContentId);
                        if (target == null) throw new CompanionException('No accessible email or landing page matches targetContentId.');
                        targetId=str(target.get('Id')); channel=contentChannel(target);
                    }
                    if (String.isBlank(targetId)) {result.status='NEEDS_CONTENT';result.message='No email or landing page is open';continue;}
                    Map<String,Object> selected;
                    String blockKey=item.blockKey;
                    if (operation != 'ADD_BLOCK') {
                        selected=resolve(item.blockId,current,placedBlocks,blocks,brands.keySet(),channel,brand);
                        blockKey=str(selected.get('sectionKey'));
                        if (String.isBlank(item.brandKey) && !String.isBlank(str(selected.get('brandKey')))) brand=str(selected.get('brandKey'));
                    }
                    CO_Blocks__c block=blocks.get(blockKey);
                    if (!brands.containsKey(brand) || !eligible(block,channel,brand)) throw new CompanionException('This block is not available for Agentforce in this channel and brand.');
                    String blockId=selected == null ? uuid() : str(selected.get('blockId'));
                    if(operation!='ADD_BLOCK' && mutationTargets.contains(blockId))throw new CompanionException('Only one change per placed block can be queued in a batch. Combine the requested field changes.');
                    Map<String,Object> payload=new Map<String,Object>{'blockId'=>blockId};
                    if (operation != 'DELETE_BLOCK') {
                        Map<String,Object> fields=new Map<String,Object>();
                        if (selected != null && selected.get('fields') instanceof Map<String,Object>) fields.putAll((Map<String,Object>)selected.get('fields'));
                        fields.putAll(mapJson(item.fieldsJson));
                        AsUgoContentGeneratorDTOs.GenerateRequest request=new AsUgoContentGeneratorDTOs.GenerateRequest();
                        request.blockKey=blockKey;request.brandKey=brand;request.channel=channel;request.fieldsJson=JSON.serialize(fields);
                        AsUgoContentGeneratorBlockRepository.BlockBundle bundle=new AsUgoContentGeneratorBlockRepository.BlockBundle();
                        bundle.block=block;bundle.fields=AsUgoContentGeneratorBlockRepository.parseFieldDefinitions(block.T_Field_Definitions_JSON__c);
                        AsUgoContentGeneratorDTOs.GenerateResponse rendered=AsUgoContentGeneratorRenderService.generatePrepared(request,brands.get(brand),bundle);
                        if (!rendered.success) throw new CompanionException(JSON.serialize(rendered.errors));
                        payload.put('blockKey',blockKey);payload.put('brandKey',brand);payload.put('channel',channel);payload.put('fields',fields);payload.put('generatedHtml',rendered.generatedHtml);
                        payload.put('label',selected == null ? block.Name : selected.get('label'));
                        payload.put('instanceName',selected == null ? block.Name : selected.get('instanceName'));
                        if (operation == 'ADD_BLOCK') payload.put('afterBlockId',item.afterBlockId);
                    }
                    String encoded=JSON.serialize(payload);
                    if (encoded.length()>131072) throw new CompanionException('Rendered block exceeds the command size limit.');
                    result.blockId=blockId;result.correlationId=uuid();
                    commands.add(new CO_Email_Companion_Commands__c(OwnerId=UserInfo.getUserId(),T_Command__c=operation,T_Payload__c=encoded,T_Target_Content_Id__c=targetId,T_Correlation_Id__c=result.correlationId,T_Status__c='QUEUED'));
                    mutationTargets.add(blockId);
                    queuedIndexes.add(outputs.size()-1);
                } catch (Exception e) {result.status='ERROR';result.message=e.getMessage();}
            }
            if (!commands.isEmpty()) {
                Database.SaveResult[] saved=Database.insert(commands,false,AccessLevel.USER_MODE);
                List<CO_Email_Companion_Command__e> pings=new List<CO_Email_Companion_Command__e>();
                for (Integer i=0;i<saved.size();i++) {
                    Output result=outputs[queuedIndexes[i]];
                    if (saved[i].isSuccess()) {result.status='QUEUED';result.message='Change queued for the CMS editor.';pings.add(new CO_Email_Companion_Command__e(T_User_Id__c=UserInfo.getUserId(),T_Correlation_Id__c=result.correlationId));}
                    else {result.status='ERROR';result.message=saved[i].getErrors()[0].getMessage();}
                }
                // A ping is only an optimization; durable queued rows are also polled.
                if (!pings.isEmpty()) EventBus.publish(pings);
            }
        } catch (Exception e) {
            outputs.clear();
            for (Input item : inputs) {Output result=new Output();result.message=e.getMessage();outputs.add(result);}
        }
        return outputs;
    }
    private static Map<String,Object> resolve(String idValue,CO_Email_Companion_Sessions__c current,List<Map<String,Object>> items,Map<String,CO_Blocks__c> blocks,Set<String> activeBrands,String channel,String brand) {
        String wanted=String.isBlank(idValue) ? current.T_Selected_Block_Id__c : idValue;
        if (!String.isBlank(wanted)) {
            for (Map<String,Object> p : items) if (str(p.get('blockId')) == wanted) return p;
            throw new CompanionException('The requested or selected block is no longer in the editor.');
        }
        List<Map<String,Object>> candidates=new List<Map<String,Object>>();List<String> labels=new List<String>();
        for (Map<String,Object> p : items) {
            String placedBrand=String.isBlank(str(p.get('brandKey'))) ? brand : str(p.get('brandKey'));
            if (activeBrands.contains(placedBrand) && eligible(blocks.get(str(p.get('sectionKey'))),channel,placedBrand)) {candidates.add(p);labels.add(str(p.get('label'))+' ['+str(p.get('blockId'))+']');}
        }
        if (candidates.size()==1) return candidates[0];
        throw new CompanionException(candidates.isEmpty() ? 'There are no Agentforce-editable placed blocks.' : 'Choose a candidate from context: '+String.join(labels,', '));
    }
    public static String uuid() {
        String hex=EncodingUtil.convertToHex(Crypto.generateAesKey(128)).toLowerCase();
        return hex.substring(0,8)+'-'+hex.substring(8,12)+'-'+hex.substring(12,16)+'-'+hex.substring(16,20)+'-'+hex.substring(20);
    }
    public static String contentChannel(SObject row) { return str(row.get('ContentTypeFullyQualifiedName')) == 'sfdc_cms__landingPage' ? 'Landing' : 'Email'; }
    public static Map<String,SObject> contentByKeys(Set<String> keys) {
        Map<String,SObject> result=new Map<String,SObject>();if(keys.isEmpty())return result;
        Set<Id> ids=new Set<Id>();
        for(String key:keys) {try {ids.add((Id)key);}catch(Exception ignored){/* Content keys are not Salesforce IDs. */}}
        for(SObject row:Database.queryWithBinds('SELECT Id, Name, ContentKey, ContentTypeFullyQualifiedName FROM ManagedContent WHERE (Id IN :ids OR ContentKey IN :keys) AND ContentTypeFullyQualifiedName IN (\'sfdc_cms__email\',\'sfdc_cms__landingPage\')',new Map<String,Object>{'ids'=>ids,'keys'=>keys},AccessLevel.USER_MODE)) {
            result.put(str(row.get('Id')),row);result.put(str(row.get('ContentKey')),row);
        }
        return result;
    }
    public static List<Output> find(List<Input> inputs) {
        List<Output> results=new List<Output>();if(inputs==null || inputs.isEmpty())return results;
        List<String> clauses=new List<String>();Map<String,Object> binds=new Map<String,Object>();
        for(Integer i=0;i<inputs.size();i++) if(inputs[i]!=null && !String.isBlank(inputs[i].searchText)) {
            clauses.add('Name LIKE :term'+i);binds.put('term'+i,'%'+inputs[i].searchText.replace('\\','\\\\').replace('%','\\%').replace('_','\\_')+'%');
        }
        try {
            List<SObject> matches=clauses.isEmpty()?new List<SObject>():Database.queryWithBinds('SELECT Id,Name,ContentKey,ContentTypeFullyQualifiedName,LastModifiedDate FROM ManagedContent WHERE ContentTypeFullyQualifiedName IN (\'sfdc_cms__email\',\'sfdc_cms__landingPage\') AND ('+String.join(clauses,' OR ')+') ORDER BY LastModifiedDate DESC LIMIT 2000',binds,AccessLevel.USER_MODE);
            for(Input item:inputs) {
                Output result=new Output();results.add(result);
                if(item==null || String.isBlank(item.searchText)){result.message='searchText is required.';continue;}
                List<Object> found=new List<Object>();
                for(SObject row:matches) if(str(row.get('Name')).toLowerCase().contains(item.searchText.toLowerCase()) && found.size()<10) found.add(new Map<String,Object>{'id'=>row.get('Id'),'name'=>row.get('Name'),'channel'=>contentChannel(row)});
                if(matches.size()==2000 && found.size()<10){result.message='This combined search is too broad. Use a more specific name and search again.';continue;}
                result.status='SUCCESS';result.message='Matching content loaded.';result.contentsJson=JSON.serialize(found);
            }
        }catch(Exception e){for(Input item:inputs){Output result=new Output();result.message=e.getMessage();results.add(result);}}
        return results;
    }
}