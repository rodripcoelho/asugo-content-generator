public with sharing class AsUgoContentGeneratorInvocable {
    public class Request {
        @InvocableVariable(label='Brand Key')
        public String brandKey;
        @InvocableVariable(label='Channel' required=true)
        public String channel;
        @InvocableVariable(label='Block Key' required=true)
        public String blockKey;
        @InvocableVariable(label='Fields JSON')
        public String fieldsJson;
    }

    public class Response {
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Generated HTML')
        public String generatedHtml;
        @InvocableVariable(label='Preview HTML')
        public String previewHtml;
        @InvocableVariable(label='Warnings JSON')
        public String warningsJson;
        @InvocableVariable(label='Errors JSON')
        public String errorsJson;
    }

    @InvocableMethod(label='Generate Content Generator Block' description='Generates a stateless Salesforce CMS-compatible HTML block from a brand, channel, block, and JSON field values.')
    public static List<Response> generateBlocks(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request item : requests == null ? new List<Request>() : requests) {
            AsUgoContentGeneratorDTOs.GenerateResponse generated;
            String blockKey = item == null ? null : item.blockKey;
            String channel = item == null ? null : item.channel;
            AsUgoContentGeneratorBlockRepository.BlockBundle bundle = AsUgoContentGeneratorBlockRepository.getBundle(blockKey, channel, false);
            if (bundle == null || bundle.block.C_Agentforce_Enabled__c != true) {
                generated = new AsUgoContentGeneratorDTOs.GenerateResponse();
                generated.errors.add(new AsUgoContentGeneratorDTOs.Message('BLOCK_NOT_AGENTFORCE_ENABLED', 'No active Agentforce-enabled block was found for the requested channel.', 'blockKey', 'Error'));
                generated.success = false;
            } else {
                AsUgoContentGeneratorDTOs.GenerateRequest request = new AsUgoContentGeneratorDTOs.GenerateRequest();
                request.brandKey = item.brandKey;
                request.blockKey = item.blockKey;
                request.channel = item.channel;
                request.fieldsJson = item.fieldsJson;
                request.source = 'Agentforce';
                generated = AsUgoContentGeneratorRenderService.generate(request);
            }

            Response response = new Response();
            response.success = generated.success;
            response.generatedHtml = generated.generatedHtml;
            response.previewHtml = generated.previewHtml;
            response.warningsJson = JSON.serialize(generated.warnings);
            response.errorsJson = JSON.serialize(generated.errors);
            responses.add(response);
        }
        return responses;
    }
}