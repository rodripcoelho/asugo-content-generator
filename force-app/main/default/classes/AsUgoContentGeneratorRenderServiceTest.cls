@IsTest
private class AsUgoContentGeneratorRenderServiceTest {
    @TestSetup
    static void setupData() {
        CO_Brands__c brand = new CO_Brands__c(
            Name = 'Test Brand',
            T_Brand_Key__c = 'test_brand',
            C_Status__c = 'Active',
            C_Is_Default__c = true,
            C_Primary_Color__c = '#123456',
            C_Secondary_Color__c = '#abcdef',
            C_Background_Color__c = '#ffffff',
            C_Text_Color__c = '#222222',
            C_Link_Color__c = '#123456',
            C_CTA_Button_Color__c = '#123456',
            C_CTA_Button_Text_Color__c = '#ffffff',
            C_CTA_Border_Radius__c = '4px',
            C_Font_Family__c = 'Arial, Helvetica, sans-serif',
            C_Logo_Url__c = 'https://example.com/logo.png',
            C_Unsubscribe_Link__c = '%%unsub_center_url%%',
            C_Preference_Centre_Link__c = '%%profile_center_url%%'
        );
        insert brand;

        CO_Categories__c category = new CO_Categories__c(
            Name = 'CTA',
            T_Category_Key__c = 'cta',
            C_Sort_Order__c = 10
        );
        insert category;

        insert new List<CO_Blocks__c>{
            new CO_Blocks__c(
                Name = 'CTA Test',
                T_Block_Key__c = 'cta_test',
                C_Status__c = 'Active',
                C_Channel_Availability__c = 'Both',
                C_Category__c = category.Id,
                C_Sort_Order__c = 1,
                C_Agentforce_Enabled__c = true,
                C_Html_Template__c = '<a href="{{field.ctaUrl}}" style="background:{{brand.buttonColor}};color:{{brand.buttonTextColor}};">{{field.ctaText}}</a><div>{{field.supportingText}}</div>',
                T_Field_Definitions_JSON__c = '[' +
                    '{"fieldKey":"ctaText","label":"CTA text","fieldType":"Text","required":true,"sortOrder":1},' +
                    '{"fieldKey":"ctaUrl","label":"CTA URL","fieldType":"Url","required":true,"sortOrder":2},' +
                    '{"fieldKey":"supportingText","label":"Supporting text","fieldType":"Textarea","required":false,"sortOrder":3}' +
                ']'
            ),
            new CO_Blocks__c(
                Name = 'Landing Only',
                T_Block_Key__c = 'landing_only_test',
                C_Status__c = 'Active',
                C_Channel_Availability__c = 'Landing',
                C_Category__c = category.Id,
                C_Html_Template__c = '<section>{{field.headline}}</section>',
                T_Field_Definitions_JSON__c = '[{"fieldKey":"headline","label":"Headline","fieldType":"Text","required":true,"sortOrder":1}]'
            ),
            new CO_Blocks__c(
                Name = 'Draft Preview',
                T_Block_Key__c = 'draft_preview_test',
                C_Status__c = 'Draft',
                C_Channel_Availability__c = 'Email',
                C_Category__c = category.Id,
                C_Html_Template__c = '<table><tr><td>{{field.headline}}</td></tr></table>',
                T_Field_Definitions_JSON__c = '[{"fieldKey":"headline","label":"Headline","fieldType":"Text","required":true,"defaultValue":"Draft headline","sortOrder":1}]'
            )
        };
    }

    @IsTest
    static void generatesCtaWithBrandStyles() {
        AsUgoContentGeneratorDTOs.GenerateRequest request = new AsUgoContentGeneratorDTOs.GenerateRequest();
        request.brandKey = 'test_brand';
        request.channel = 'Email';
        request.blockKey = 'cta_test';
        request.fieldsJson = '{"ctaText":"Register now","ctaUrl":"https://example.com/register","supportingText":"Seats are limited."}';

        Test.startTest();
        AsUgoContentGeneratorDTOs.GenerateResponse response = AsUgoContentGeneratorRenderService.generate(request);
        Test.stopTest();

        System.assertEquals(true, response.success, JSON.serialize(response.errors));
        System.assert(response.generatedHtml.contains('Register now'));
        System.assert(response.generatedHtml.contains('#123456'));
        System.assert(!response.generatedHtml.contains('{{'));
    }

    @IsTest
    static void validatesRequiredFieldsAndUnsafeUrls() {
        AsUgoContentGeneratorDTOs.GenerateRequest request = new AsUgoContentGeneratorDTOs.GenerateRequest();
        request.brandKey = 'test_brand';
        request.channel = 'Email';
        request.blockKey = 'cta_test';
        request.fieldsJson = '{"ctaUrl":"javascript:alert(1)"}';

        AsUgoContentGeneratorDTOs.GenerateResponse response = AsUgoContentGeneratorRenderService.generate(request);

        System.assertEquals(false, response.success);
        System.assert(response.errors.size() >= 2, JSON.serialize(response.errors));
    }

    @IsTest
    static void hidesLandingOnlyBlocksForEmail() {
        List<AsUgoContentGeneratorDTOs.SectionSummary> blocks = AsUgoContentGeneratorBlockRepository.listBlocks('Email', false);
        for (AsUgoContentGeneratorDTOs.SectionSummary block : blocks) {
            System.assertNotEquals('landing_only_test', block.sectionKey);
        }
    }

    @IsTest
    static void adminPreviewCanRenderDraftBlocks() {
        AsUgoContentGeneratorDTOs.GenerateRequest request = new AsUgoContentGeneratorDTOs.GenerateRequest();
        request.brandKey = 'test_brand';
        request.channel = 'Email';
        request.blockKey = 'draft_preview_test';
        request.fieldsJson = '{"headline":"Draft record page preview"}';

        AsUgoContentGeneratorDTOs.GenerateResponse standardResponse = AsUgoContentGeneratorRenderService.generate(request);
        AsUgoContentGeneratorDTOs.GenerateResponse adminResponse = AsUgoContentGeneratorRenderService.previewForAdmin(request);

        System.assertEquals(false, standardResponse.success);
        System.assertEquals(true, adminResponse.success, JSON.serialize(adminResponse.errors));
        System.assert(adminResponse.previewHtml.contains('Draft record page preview'));
    }

    @IsTest
    static void invocableRequiresAgentforceEnabledBlock() {
        AsUgoContentGeneratorInvocable.Request request = new AsUgoContentGeneratorInvocable.Request();
        request.brandKey = 'test_brand';
        request.channel = 'Email';
        request.blockKey = 'cta_test';
        request.fieldsJson = '{"ctaText":"Act now","ctaUrl":"https://example.com","supportingText":"Generated through an invocable action."}';

        List<AsUgoContentGeneratorInvocable.Response> responses =
            AsUgoContentGeneratorInvocable.generateBlocks(new List<AsUgoContentGeneratorInvocable.Request>{ request });

        System.assertEquals(1, responses.size());
        System.assertEquals(true, responses[0].success, responses[0].errorsJson);
        System.assert(responses[0].generatedHtml.contains('Act now'));
    }
}