/** CMS bridge endpoints; ownership checks supplement private object sharing. */
public with sharing class ACI_EmailCompanion_Controller {
    public class Command {
        @AuraEnabled public String command;
        @AuraEnabled public String payload;
        @AuraEnabled public String correlationId;
        @AuraEnabled public String targetContentId;
    }
    @AuraEnabled
    public static void saveSession(String sessionJson) {
        Map<String,Object> data=ACI_EmailCompanion_Manager.mapJson(sessionJson);
        Object placed=data.get('placedBlocks');
        if (!(placed instanceof List<Object>)) throw new AuraHandledException('placedBlocks must be an array.');
        String blocks=JSON.serialize(placed);
        if(blocks.length()>131072)throw new AuraHandledException('Editor context is too large.');
        CO_Email_Companion_Sessions__c row=new CO_Email_Companion_Sessions__c(
            OwnerId=UserInfo.getUserId(),T_Session_Key__c=UserInfo.getUserId(),
            C_Content_Id__c=ACI_EmailCompanion_Manager.str(data.get('contentId')),
            C_Content_Name__c=ACI_EmailCompanion_Manager.str(data.get('contentName')),
            C_Channel__c=AsUgoContentGeneratorBlockRepository.normalizeChannel(ACI_EmailCompanion_Manager.str(data.get('channel'))),
            C_Brand_Key__c=ACI_EmailCompanion_Manager.str(data.get('brandKey')),
            T_Blocks_JSON__c=blocks,T_Selected_Block_Id__c=ACI_EmailCompanion_Manager.str(data.get('selectedBlockId')),
            T_Last_Seen__c=System.now(),T_Is_Open__c=data.get('isOpen')==true && !String.isBlank(ACI_EmailCompanion_Manager.str(data.get('contentId'))));
        upsert as user row T_Session_Key__c;
    }
    @AuraEnabled
    public static void closeSession() {
        CO_Email_Companion_Sessions__c current=ACI_EmailCompanion_Manager.session();
        if(current!=null)update as user new CO_Email_Companion_Sessions__c(Id=current.Id,T_Is_Open__c=false,T_Last_Seen__c=System.now());
    }
    @AuraEnabled
    public static List<Command> pullPending(Integer maxItems,String contentId) {
        List<Command> result=new List<Command>();
        if(String.isBlank(contentId))return result;
        Integer batchSize=maxItems==null ? 20 : Math.max(1,Math.min(50,maxItems));
        Set<String> targets=new Set<String>{contentId};
        Map<String,SObject> resolved=ACI_EmailCompanion_Manager.contentByKeys(targets);
        targets.addAll(resolved.keySet());
        Id owner=UserInfo.getUserId();
        List<CO_Email_Companion_Commands__c> candidates=[SELECT Id FROM CO_Email_Companion_Commands__c
            WHERE OwnerId=:owner AND T_Status__c='QUEUED' AND T_Processed_At__c=null
            AND (T_Target_Content_Id__c=null OR T_Target_Content_Id__c IN :targets)
            WITH USER_MODE ORDER BY CreatedDate ASC, Id ASC LIMIT :batchSize];
        Set<Id> candidateIds=new Map<Id,CO_Email_Companion_Commands__c>(candidates).keySet();
        List<CO_Email_Companion_Commands__c> rows=[SELECT Id,T_Command__c,T_Payload__c,T_Correlation_Id__c,T_Target_Content_Id__c,T_Processed_At__c
            FROM CO_Email_Companion_Commands__c WHERE OwnerId=:owner AND T_Status__c='QUEUED' AND T_Processed_At__c=null
            AND Id IN :candidateIds WITH USER_MODE FOR UPDATE];
        Map<Id,CO_Email_Companion_Commands__c> locked=new Map<Id,CO_Email_Companion_Commands__c>(rows);
        List<CO_Email_Companion_Commands__c> claims=new List<CO_Email_Companion_Commands__c>();
        for(CO_Email_Companion_Commands__c candidate:candidates) {
            CO_Email_Companion_Commands__c row=locked.get(candidate.Id);
            if(row==null)continue;
            Command item=new Command();item.command=row.T_Command__c;item.payload=row.T_Payload__c;item.correlationId=row.T_Correlation_Id__c;item.targetContentId=row.T_Target_Content_Id__c;result.add(item);
            claims.add(new CO_Email_Companion_Commands__c(Id=row.Id,T_Processed_At__c=System.now()));
        }
        // No automatic retries: a browser may have applied HTML before its acknowledgement was lost.
        if(!claims.isEmpty())update as user claims;
        return result;
    }
    @AuraEnabled
    public static void reportResult(String correlationId,String status,String message) {
        if(status!='APPLIED' && status!='FAILED')throw new AuraHandledException('Only APPLIED or FAILED may be reported.');
        Id owner=UserInfo.getUserId();
        List<CO_Email_Companion_Commands__c> rows=[SELECT Id,T_Status__c,T_Processed_At__c FROM CO_Email_Companion_Commands__c
            WHERE OwnerId=:owner AND T_Correlation_Id__c=:correlationId WITH USER_MODE LIMIT 1 FOR UPDATE];
        if(rows.isEmpty() || rows[0].T_Processed_At__c==null)throw new AuraHandledException('No claimed command belongs to this user.');
        if(rows[0].T_Status__c!='QUEUED')return;
        update as user new CO_Email_Companion_Commands__c(Id=rows[0].Id,T_Status__c=status,T_Result_Message__c=message==null?null:message.left(255),T_Processed_At__c=System.now());
    }
}