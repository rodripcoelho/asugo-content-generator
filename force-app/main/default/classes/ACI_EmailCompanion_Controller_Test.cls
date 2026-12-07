@IsTest
private class ACI_EmailCompanion_Controller_Test {
    @IsTest static void claimOnceAndReport() {
        insert new List<CO_Email_Companion_Commands__c>{
            new CO_Email_Companion_Commands__c(T_Command__c='DELETE_BLOCK',T_Payload__c='{"blockId":"one"}',T_Target_Content_Id__c='test-content',T_Correlation_Id__c='mine',T_Status__c='QUEUED'),
            new CO_Email_Companion_Commands__c(T_Command__c='DELETE_BLOCK',T_Payload__c='{"blockId":"two"}',T_Target_Content_Id__c='other-content',T_Correlation_Id__c='other',T_Status__c='QUEUED')};
        Assert.areEqual(0,ACI_EmailCompanion_Controller.pullPending(10,null).size());
        List<ACI_EmailCompanion_Controller.Command> commands=ACI_EmailCompanion_Controller.pullPending(10,'test-content');
        Assert.areEqual(1,commands.size());Assert.areEqual('mine',commands[0].correlationId);Assert.areEqual('DELETE_BLOCK',commands[0].command);
        Assert.areEqual(0,ACI_EmailCompanion_Controller.pullPending(10,'test-content').size());
        ACI_EmailCompanion_Controller.reportResult('mine','APPLIED','Done');
        ACI_EmailCompanion_Controller.reportResult('mine','FAILED','Late duplicate');
        Assert.areEqual('APPLIED',[SELECT T_Status__c FROM CO_Email_Companion_Commands__c WHERE T_Correlation_Id__c='mine'].T_Status__c);
        Boolean rejected=false;try{ACI_EmailCompanion_Controller.reportResult('other','APPLIED','Not claimed');}catch(AuraHandledException e){rejected=true;}Assert.isTrue(rejected);
        rejected=false;try{ACI_EmailCompanion_Controller.reportResult('mine','QUEUED','Invalid');}catch(AuraHandledException e){rejected=true;}Assert.isTrue(rejected);
        commands=ACI_EmailCompanion_Controller.pullPending(null,'other-content');Assert.areEqual(1,commands.size());
        ACI_EmailCompanion_Controller.reportResult('other','FAILED','Error');Assert.areEqual('FAILED',[SELECT T_Status__c FROM CO_Email_Companion_Commands__c WHERE T_Correlation_Id__c='other'].T_Status__c);
    }
    @IsTest static void saveReplacesSessionAndClose() {
        String body='{"contentId":"test-content","contentName":"Test","channel":"Landing","brandKey":"demo","placedBlocks":[],"isOpen":true}';
        ACI_EmailCompanion_Controller.saveSession(body);ACI_EmailCompanion_Controller.saveSession(body);
        Assert.areEqual(1,[SELECT COUNT() FROM CO_Email_Companion_Sessions__c]);Assert.isTrue(ACI_EmailCompanion_Manager.fresh(ACI_EmailCompanion_Manager.session()));
        ACI_EmailCompanion_Controller.closeSession();Assert.isFalse(ACI_EmailCompanion_Manager.session().T_Is_Open__c);
        Boolean rejected=false;try{ACI_EmailCompanion_Controller.saveSession('{"placedBlocks":{}}');}catch(AuraHandledException e){rejected=true;}Assert.isTrue(rejected);
    }
    @IsTest static void cannotClaimOtherOwnersCommands() {
        User other=new User(Alias='otherusr',Email='other@example.invalid',EmailEncodingKey='UTF-8',LastName='Companion',LanguageLocaleKey='en_US',LocaleSidKey='en_US',TimeZoneSidKey='Europe/Brussels',ProfileId=UserInfo.getProfileId(),Username='companion.'+ACI_EmailCompanion_Manager.uuid()+'@example.invalid');
        insert other;
        System.runAs(other){insert new CO_Email_Companion_Commands__c(T_Command__c='DELETE_BLOCK',T_Payload__c='{}',T_Target_Content_Id__c='test-content',T_Correlation_Id__c='foreign',T_Status__c='QUEUED');}
        Assert.areEqual(0,ACI_EmailCompanion_Controller.pullPending(10,'test-content').size());
        Boolean rejected=false;try{ACI_EmailCompanion_Controller.reportResult('foreign','APPLIED','No');}catch(AuraHandledException e){rejected=true;}Assert.isTrue(rejected);
    }
    @IsTest static void claimsOldestCommandFirst() {
        List<CO_Email_Companion_Commands__c> commands=new List<CO_Email_Companion_Commands__c>();
        for(String correlation:new List<String>{'newer','older'})commands.add(new CO_Email_Companion_Commands__c(T_Command__c='DELETE_BLOCK',T_Payload__c='{}',T_Target_Content_Id__c='test-content',T_Correlation_Id__c=correlation,T_Status__c='QUEUED'));
        insert commands;Test.setCreatedDate(commands[1].Id,System.now().addMinutes(-1));
        Assert.areEqual('older',ACI_EmailCompanion_Controller.pullPending(1,'test-content')[0].correlationId);
        Assert.areEqual('newer',ACI_EmailCompanion_Controller.pullPending(1,'test-content')[0].correlationId);
    }
}