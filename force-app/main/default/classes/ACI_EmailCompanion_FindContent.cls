public with sharing class ACI_EmailCompanion_FindContent {
    public class Request {
        @InvocableVariable(label='searchText' required=true) public String searchText;
    }
    public class Result {
        @InvocableVariable(label='status') public String status;
        @InvocableVariable(label='message') public String message;
        @InvocableVariable(label='contentsJson') public String contentsJson;
    }
    @InvocableMethod(label='Email Companion: Find Content' description='Find an email or landing page by name when no editor is open.')
    public static List<Result> run(List<Request> requests) {
        List<ACI_EmailCompanion_Manager.Input> inputs = new List<ACI_EmailCompanion_Manager.Input>();
        if (requests != null) for (Request request : requests) inputs.add(request == null ? null : (ACI_EmailCompanion_Manager.Input)JSON.deserialize(JSON.serialize(request), ACI_EmailCompanion_Manager.Input.class));
        List<Result> results = new List<Result>();
        for (ACI_EmailCompanion_Manager.Output item : ACI_EmailCompanion_Manager.find(inputs)) results.add((Result)JSON.deserialize(JSON.serialize(item), Result.class));
        return results;
    }
}