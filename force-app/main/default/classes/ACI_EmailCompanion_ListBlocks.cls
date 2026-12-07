public with sharing class ACI_EmailCompanion_ListBlocks {
    public class Request {
        @InvocableVariable(label='channel') public String channel;
        @InvocableVariable(label='brandKey') public String brandKey;
    }
    public class Result {
        @InvocableVariable(label='status') public String status;
        @InvocableVariable(label='message') public String message;
        @InvocableVariable(label='blocksJson') public String blocksJson;
    }
    @InvocableMethod(label='Email Companion: List Blocks' description='List blocks available for Agentforce in this channel and brand.')
    public static List<Result> run(List<Request> requests) {
        List<ACI_EmailCompanion_Manager.Input> inputs = new List<ACI_EmailCompanion_Manager.Input>();
        if (requests != null) for (Request request : requests) inputs.add(request == null ? null : (ACI_EmailCompanion_Manager.Input)JSON.deserialize(JSON.serialize(request), ACI_EmailCompanion_Manager.Input.class));
        List<Result> results = new List<Result>();
        for (ACI_EmailCompanion_Manager.Output item : ACI_EmailCompanion_Manager.execute('LIST', inputs)) results.add((Result)JSON.deserialize(JSON.serialize(item), Result.class));
        return results;
    }
}