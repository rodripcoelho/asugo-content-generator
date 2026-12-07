public with sharing class AsUgoContentGeneratorRenderService {
    public static AsUgoContentGeneratorDTOs.GenerateResponse preview(AsUgoContentGeneratorDTOs.GenerateRequest request) {
        return generate(request);
    }

    public static AsUgoContentGeneratorDTOs.GenerateResponse previewForAdmin(AsUgoContentGeneratorDTOs.GenerateRequest request) {
        return generate(request, true);
    }

    public static AsUgoContentGeneratorDTOs.GenerateResponse generate(AsUgoContentGeneratorDTOs.GenerateRequest request) {
        return generate(request, false);
    }

    private static AsUgoContentGeneratorDTOs.GenerateResponse generate(AsUgoContentGeneratorDTOs.GenerateRequest request, Boolean adminMode) {
        AsUgoContentGeneratorDTOs.GenerateResponse response = new AsUgoContentGeneratorDTOs.GenerateResponse();
        try {
            if (request == null) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('REQUEST_REQUIRED', 'A generation request is required.', null, 'Error'));
                return response;
            }

            String channel = AsUgoContentGeneratorBlockRepository.normalizeChannel(request.channel);
            CO_Brands__c brand = String.isBlank(request.brandKey) ? null : AsUgoContentGeneratorBrandRepository.getBrandByKey(request.brandKey);
            if (brand == null) {
                brand = AsUgoContentGeneratorBrandRepository.getDefaultBrand();
            }
            if (brand == null) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('BRAND_NOT_FOUND', 'No active brand was found.', 'brandKey', 'Error'));
                return response;
            }

            String blockKey = firstNonBlank(request.blockKey, request.sectionKey, null);
            if (String.isBlank(blockKey)) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('BLOCK_REQUIRED', 'A block key is required.', 'blockKey', 'Error'));
                return response;
            }

            AsUgoContentGeneratorBlockRepository.BlockBundle bundle = AsUgoContentGeneratorBlockRepository.getBundle(blockKey, channel, adminMode == true);
            if (bundle == null) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('BLOCK_NOT_FOUND', adminMode == true ? 'No block was found for the requested key.' : 'No active block was found for the requested channel.', 'blockKey', 'Error'));
                return response;
            }
            if (adminMode == true && !isChannelAllowed(bundle.block, channel)) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('CHANNEL_NOT_ALLOWED', 'This block is not configured for the requested channel.', 'channel', 'Error'));
                return response;
            }
            if (!isBrandAllowed(bundle.block, brand.T_Brand_Key__c)) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('BRAND_NOT_ALLOWED', 'The selected brand is not available for this block.', 'brandKey', 'Error'));
                return response;
            }

            return generatePrepared(request, brand, bundle);
        } catch (Exception e) {
            response.errors.add(new AsUgoContentGeneratorDTOs.Message('UNEXPECTED_ERROR', e.getMessage(), null, 'Error'));
            response.success = false;
        }
        return response;
    }

    // Query-free entry point for callers that bulk-load and authorize their records.
    public static AsUgoContentGeneratorDTOs.GenerateResponse generatePrepared(
        AsUgoContentGeneratorDTOs.GenerateRequest request, CO_Brands__c brand,
        AsUgoContentGeneratorBlockRepository.BlockBundle bundle
    ) {
        AsUgoContentGeneratorDTOs.GenerateResponse response = new AsUgoContentGeneratorDTOs.GenerateResponse();
        try {
            if (request == null || brand == null || bundle == null || bundle.block == null) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('INPUT_REQUIRED', 'Request, brand and block are required.', null, 'Error'));
                return response;
            }
            if (!isBrandAllowed(bundle.block, brand.T_Brand_Key__c) || !isChannelAllowed(bundle.block, AsUgoContentGeneratorBlockRepository.normalizeChannel(request.channel))) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('NOT_AVAILABLE', 'Block is unavailable for this brand or channel.', null, 'Error'));
                return response;
            }
            Map<String, Object> fields = AsUgoContentGeneratorValidationService.parseJsonMap(request.fieldsJson);
            Map<String, Object> defaults = AsUgoContentGeneratorValidationService.parseJsonMap(bundle.block.T_Default_Values_JSON__c);
            AsUgoContentGeneratorValidationService.ValidationResult validation = AsUgoContentGeneratorValidationService.normalizeAndValidate(bundle.fields, fields, defaults, response);

            Map<String, Map<String, String>> scopes = new Map<String, Map<String, String>>();
            scopes.put('brand', buildBrandTokens(brand));
            scopes.put('field', validation.tokenValues);
            scopes.put('system', buildSystemTokens(brand));

            String template = String.isBlank(bundle.block.C_Html_Template__c) ? '' : bundle.block.C_Html_Template__c;
            String previewTemplate = String.isBlank(bundle.block.C_Preview_Template__c) ? template : bundle.block.C_Preview_Template__c;
            String html = AsUgoContentGeneratorTokenService.render(template, scopes, response.errors);
            String previewHtml = AsUgoContentGeneratorTokenService.render(previewTemplate, scopes, response.errors);
            response.generatedHtml = AsUgoContentHtmlSanitizerService.sanitizeRenderedHtml(html);
            response.previewHtml = AsUgoContentHtmlSanitizerService.sanitizeRenderedHtml(previewHtml);
            response.success = response.errors.isEmpty();
        } catch (Exception e) {
            response.errors.add(new AsUgoContentGeneratorDTOs.Message('UNEXPECTED_ERROR', e.getMessage(), null, 'Error'));
        }
        return response;
    }

    private static Map<String, String> buildBrandTokens(CO_Brands__c brand) {
        Map<String, String> tokens = new Map<String, String>{
            'name' => AsUgoContentHtmlSanitizerService.escapeHtml(brand.Name),
            'key' => AsUgoContentHtmlSanitizerService.escapeHtml(brand.T_Brand_Key__c),
            'primaryColor' => cssOrDefault(brand.C_Primary_Color__c, '#215ca0'),
            'secondaryColor' => cssOrDefault(brand.C_Secondary_Color__c, '#00a1e0'),
            'backgroundColor' => cssOrDefault(brand.C_Background_Color__c, '#ffffff'),
            'generalBackgroundColor' => cssOrDefault(brand.C_General_Background_Color__c, '#f3f6f9'),
            'textColor' => cssOrDefault(brand.C_Text_Color__c, '#1f2933'),
            'linkColor' => cssOrDefault(brand.C_Link_Color__c, '#215ca0'),
            'labelTextColor' => cssOrDefault(firstNonBlank(brand.C_Label_Text_Color__c, brand.C_Link_Color__c, brand.C_Primary_Color__c), '#215ca0'),
            'labelFontSize' => cssOrDefault(firstNonBlank(brand.C_Label_Font_Size__c, brand.C_Link_Font_Size__c, brand.C_Body_Font_Size__c), '16px'),
            'buttonColor' => cssOrDefault(firstNonBlank(brand.C_CTA_Button_Color__c, brand.C_Primary_Color__c, null), '#215ca0'),
            'buttonTextColor' => cssOrDefault(brand.C_CTA_Button_Text_Color__c, '#ffffff'),
            'borderRadius' => cssOrDefault(brand.C_CTA_Border_Radius__c, '4px'),
            'ctaButtonColor' => cssOrDefault(firstNonBlank(brand.C_CTA_Button_Color__c, brand.C_Primary_Color__c, null), '#215ca0'),
            'ctaButtonTextColor' => cssOrDefault(brand.C_CTA_Button_Text_Color__c, '#ffffff'),
            'ctaBorderColor' => cssOrDefault(firstNonBlank(brand.C_CTA_Border_Color__c, brand.C_CTA_Button_Color__c, brand.C_Primary_Color__c), '#215ca0'),
            'ctaBorderWidth' => cssOrDefault(brand.C_CTA_Border_Width__c, '0px'),
            'ctaBorderRadius' => cssOrDefault(brand.C_CTA_Border_Radius__c, '4px'),
            'secondaryCtaButtonColor' => cssOrDefault(brand.C_Secondary_CTA_Button_Color__c, '#ffffff'),
            'secondaryCtaButtonTextColor' => cssOrDefault(firstNonBlank(brand.C_Secondary_CTA_Button_Text_Color__c, brand.C_Primary_Color__c, null), '#215ca0'),
            'secondaryCtaBorderColor' => cssOrDefault(firstNonBlank(brand.C_Secondary_CTA_Border_Color__c, brand.C_Primary_Color__c, null), '#215ca0'),
            'secondaryCtaBorderWidth' => cssOrDefault(brand.C_Secondary_CTA_Border_Width__c, '1px'),
            'secondaryCtaBorderRadius' => cssOrDefault(firstNonBlank(brand.C_Secondary_CTA_Border_Radius__c, brand.C_CTA_Border_Radius__c, null), '4px'),
            'secondaryCtaFontSize' => cssOrDefault(firstNonBlank(brand.C_Secondary_CTA_Font_Size__c, brand.C_CTA_Font_Size__c, brand.C_Body_Font_Size__c), '16px'),
            'tertiaryCtaButtonColor' => cssOrDefault(brand.C_Tertiary_CTA_Button_Color__c, '#ffffff'),
            'tertiaryCtaButtonTextColor' => cssOrDefault(firstNonBlank(brand.C_Tertiary_CTA_Button_Text_Color__c, brand.C_Link_Color__c, brand.C_Primary_Color__c), '#215ca0'),
            'tertiaryCtaBorderColor' => cssOrDefault(brand.C_Tertiary_CTA_Border_Color__c, '#ffffff'),
            'tertiaryCtaBorderWidth' => cssOrDefault(brand.C_Tertiary_CTA_Border_Width__c, '0px'),
            'tertiaryCtaBorderRadius' => cssOrDefault(firstNonBlank(brand.C_Tertiary_CTA_Border_Radius__c, brand.C_CTA_Border_Radius__c, null), '4px'),
            'tertiaryCtaFontSize' => cssOrDefault(firstNonBlank(brand.C_Tertiary_CTA_Font_Size__c, brand.C_CTA_Font_Size__c, brand.C_Body_Font_Size__c), '16px'),
            'fontFamily' => cssOrDefault(brand.C_Font_Family__c, 'Arial, Helvetica, sans-serif'),
            'fontStylesheetUrl' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_Font_Stylesheet_Url__c, false),
            'secondaryFontFamily' => cssOrDefault(brand.C_Secondary_Font_Family__c, 'Arial, Helvetica, sans-serif'),
            'headingFontFamily' => cssOrDefault(brand.C_Heading_Font_Family__c, String.isBlank(brand.C_Font_Family__c) ? 'Arial, Helvetica, sans-serif' : brand.C_Font_Family__c),
            'bodyFontFamily' => cssOrDefault(brand.C_Body_Font_Family__c, String.isBlank(brand.C_Font_Family__c) ? 'Arial, Helvetica, sans-serif' : brand.C_Font_Family__c),
            'bodyFontSize' => cssOrDefault(brand.C_Body_Font_Size__c, '16px'),
            'paragraphFontSize' => cssOrDefault(firstNonBlank(brand.C_Paragraph_Font_Size__c, brand.C_Body_Font_Size__c, null), '16px'),
            'linkFontSize' => cssOrDefault(firstNonBlank(brand.C_Link_Font_Size__c, brand.C_Body_Font_Size__c, null), '16px'),
            'ctaFontSize' => cssOrDefault(firstNonBlank(brand.C_CTA_Font_Size__c, brand.C_Body_Font_Size__c, null), '16px'),
            'footerFontSize' => cssOrDefault(firstNonBlank(brand.C_Paragraph_Font_Size__c, brand.C_Body_Font_Size__c, null), '12px'),
            'h1FontSize' => cssOrDefault(brand.C_H1_Font_Size__c, '32px'),
            'h1Color' => cssOrDefault(brand.C_H1_Color__c, String.isBlank(brand.C_Primary_Color__c) ? '#215ca0' : brand.C_Primary_Color__c),
            'h2FontSize' => cssOrDefault(brand.C_H2_Font_Size__c, '24px'),
            'h2Color' => cssOrDefault(brand.C_H2_Color__c, String.isBlank(brand.C_Text_Color__c) ? '#1f2933' : brand.C_Text_Color__c),
            'h3FontSize' => cssOrDefault(brand.C_H3_Font_Size__c, '20px'),
            'h3Color' => cssOrDefault(brand.C_H3_Color__c, String.isBlank(brand.C_Text_Color__c) ? '#1f2933' : brand.C_Text_Color__c),
            'logoUrl' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_Logo_Url__c, true),
            'logoAltText' => AsUgoContentHtmlSanitizerService.escapeHtml(firstNonBlank(brand.C_Logo_Alt_Text__c, brand.Name, 'Brand logo')),
            'viewOnlineLink' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_View_Online_Link__c, true),
            'unsubscribeLink' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_Unsubscribe_Link__c, true),
            'preferenceCentreLink' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_Preference_Centre_Link__c, true)
        };

        Map<String, Object> jsonVariables = AsUgoContentGeneratorValidationService.parseJsonMap(brand.T_Variables_JSON__c);
        for (String key : jsonVariables.keySet()) {
            if (!tokens.containsKey(key)) {
                tokens.put(key, AsUgoContentHtmlSanitizerService.escapeHtml(jsonVariables.get(key)));
            }
        }
        return tokens;
    }

    private static Map<String, String> buildSystemTokens(CO_Brands__c brand) {
        return new Map<String, String>{
            'currentYear' => String.valueOf(Date.today().year()),
            'viewOnlineLink' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_View_Online_Link__c, true),
            'unsubscribeLink' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_Unsubscribe_Link__c, true),
            'preferenceCentreLink' => AsUgoContentHtmlSanitizerService.sanitizeUrl(brand.C_Preference_Centre_Link__c, true)
        };
    }

    private static Boolean isBrandAllowed(CO_Blocks__c block, String brandKey) {
        if (block == null || block.C_Brand_Availability__c != 'Selected') {
            return true;
        }
        String selectedBrandKeys = block.T_Selected_Brand_Keys__c == null ? '' : block.T_Selected_Brand_Keys__c;
        for (String allowedKey : selectedBrandKeys.split(';')) {
            if (!String.isBlank(allowedKey) && allowedKey.trim() == brandKey) {
                return true;
            }
        }
        return false;
    }

    private static Boolean isChannelAllowed(CO_Blocks__c block, String channel) {
        if (block == null) {
            return false;
        }
        return block.C_Channel_Availability__c == channel || block.C_Channel_Availability__c == 'Both';
    }

    private static String firstNonBlank(String firstValue, String secondValue, String thirdValue) {
        if (!String.isBlank(firstValue)) return firstValue;
        if (!String.isBlank(secondValue)) return secondValue;
        return thirdValue;
    }

    private static String cssOrDefault(String value, String fallback) {
        return AsUgoContentHtmlSanitizerService.sanitizeCssValue(String.isBlank(value) ? fallback : value);
    }
}