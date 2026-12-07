public with sharing class ACI_EmailCompanion_DeleteBlock {
    public class Request {
        @InvocableVariable(label='blockId') public String blockId;
    }
    public class Result {
        @InvocableVariable(label='status') public String status;
        @InvocableVariable(label='message') public String message;
        @InvocableVariable(label='blockId') public String blockId;
        @InvocableVariable(label='correlationId') public String correlationId;
    }
    @InvocableMethod(label='Email Companion: Delete Block' description='Queue a CMS block change; the open editor applies it.')
    public static List<Result> run(List<Request> requests) {
        List<ACI_EmailCompanion_Manager.Input> inputs = new List<ACI_EmailCompanion_Manager.Input>();
        if (requests != null) for (Request request : requests) inputs.add(request == null ? null : (ACI_EmailCompanion_Manager.Input)JSON.deserialize(JSON.serialize(request), ACI_EmailCompanion_Manager.Input.class));
        List<Result> results = new List<Result>();
        for (ACI_EmailCompanion_Manager.Output item : ACI_EmailCompanion_Manager.execute('DELETE_BLOCK', inputs)) results.add((Result)JSON.deserialize(JSON.serialize(item), Result.class));
        return results;
    }
}