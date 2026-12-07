public with sharing class ACI_EmailCompanion_GetContext {
    public class Request {
        @InvocableVariable(label='contextHint') public String contextHint;
    }
    public class Result {
        @InvocableVariable(label='status') public String status;
        @InvocableVariable(label='message') public String message;
        @InvocableVariable(label='isEditorOpen') public Boolean isEditorOpen;
        @InvocableVariable(label='contentId') public String contentId;
        @InvocableVariable(label='contentName') public String contentName;
        @InvocableVariable(label='channel') public String channel;
        @InvocableVariable(label='brandKey') public String brandKey;
        @InvocableVariable(label='selectedBlockId') public String selectedBlockId;
        @InvocableVariable(label='placedBlocksJson') public String placedBlocksJson;
    }
    @InvocableMethod(label='Email Companion: Get Context' description='Read the current email or landing page before every edit.')
    public static List<Result> run(List<Request> requests) {
        List<ACI_EmailCompanion_Manager.Input> inputs = new List<ACI_EmailCompanion_Manager.Input>();
        if (requests != null) for (Request request : requests) inputs.add(request == null ? null : (ACI_EmailCompanion_Manager.Input)JSON.deserialize(JSON.serialize(request), ACI_EmailCompanion_Manager.Input.class));
        List<Result> results = new List<Result>();
        for (ACI_EmailCompanion_Manager.Output item : ACI_EmailCompanion_Manager.execute('CONTEXT', inputs)) results.add((Result)JSON.deserialize(JSON.serialize(item), Result.class));
        return results;
    }
}