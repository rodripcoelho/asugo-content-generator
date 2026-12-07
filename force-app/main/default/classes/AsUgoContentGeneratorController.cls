public with sharing class AsUgoContentGeneratorController {
    private static final List<String> DEFAULT_CATEGORY_NAMES = new List<String>{ 'Header', 'Hero', 'Text', 'CTA', 'Image', 'Footer', 'Legal', 'Form', 'Custom' };

    @AuraEnabled(cacheable=true)
    public static List<AsUgoContentGeneratorDTOs.BrandSummary> listBrands(Boolean includeInactive) {
        List<AsUgoContentGeneratorDTOs.BrandSummary> summaries = new List<AsUgoContentGeneratorDTOs.BrandSummary>();
        for (CO_Brands__c brand : AsUgoContentGeneratorBrandRepository.listBrands(includeInactive)) {
            summaries.add(toBrandSummary(brand));
        }
        return summaries;
    }

    @AuraEnabled(cacheable=true)
    public static String getDefaultBrandKey() {
        CO_Brands__c brand = AsUgoContentGeneratorBrandRepository.getDefaultBrand();
        return brand == null ? null : brand.T_Brand_Key__c;
    }

    @AuraEnabled(cacheable=true)
    public static List<AsUgoContentGeneratorDTOs.SectionSummary> listSections(String channel) {
        return AsUgoContentGeneratorBlockRepository.listBlocks(channel, false);
    }

    @AuraEnabled(cacheable=true)
    public static List<AsUgoContentGeneratorDTOs.SectionSummary> listSectionsForAdmin() {
        return AsUgoContentGeneratorBlockRepository.listBlocks(null, true);
    }

    @AuraEnabled(cacheable=true)
    public static AsUgoContentGeneratorDTOs.SectionDetail getSectionDetail(String sectionKey, String channel) {
        return AsUgoContentGeneratorBlockRepository.toDetail(AsUgoContentGeneratorBlockRepository.getBundle(sectionKey, channel, false));
    }

    @AuraEnabled(cacheable=true)
    public static AsUgoContentGeneratorDTOs.SectionDetail getSectionDetailForAdmin(String sectionKey) {
        return AsUgoContentGeneratorBlockRepository.toDetail(AsUgoContentGeneratorBlockRepository.getBundle(sectionKey, null, true));
    }

    @AuraEnabled
    public static AsUgoContentGeneratorDTOs.GenerateResponse renderPreview(String requestJson) {
        return AsUgoContentGeneratorRenderService.preview(parseGenerateRequest(requestJson));
    }

    @AuraEnabled
    public static AsUgoContentGeneratorDTOs.GenerateResponse renderAdminPreview(String requestJson) {
        return AsUgoContentGeneratorRenderService.previewForAdmin(parseGenerateRequest(requestJson));
    }

    @AuraEnabled
    public static AsUgoContentGeneratorDTOs.GenerateResponse generateContent(String requestJson) {
        return AsUgoContentGeneratorRenderService.generate(parseGenerateRequest(requestJson));
    }

    @AuraEnabled
    public static List<AsUgoContentGeneratorDTOs.CategorySummary> listBlockCategories() {
        assertCategoryReadAccess();
        Map<Id, Integer> countsById = blockCountsByCategory();
        List<AsUgoContentGeneratorDTOs.CategorySummary> categories = new List<AsUgoContentGeneratorDTOs.CategorySummary>();
        for (CO_Categories__c row : [
            SELECT Id, Name, T_Category_Key__c, C_Sort_Order__c
            FROM CO_Categories__c
            WITH USER_MODE
            ORDER BY C_Sort_Order__c ASC NULLS LAST, Name ASC
        ]) {
            AsUgoContentGeneratorDTOs.CategorySummary summary = toCategorySummary(row);
            summary.blockCount = countsById.get(row.Id) == null ? 0 : countsById.get(row.Id);
            categories.add(summary);
        }
        if (categories.isEmpty()) {
            Decimal sortOrder = 10;
            for (String defaultName : DEFAULT_CATEGORY_NAMES) {
                AsUgoContentGeneratorDTOs.CategorySummary summary = new AsUgoContentGeneratorDTOs.CategorySummary();
                summary.name = defaultName;
                summary.categoryKey = normalizeKey(defaultName);
                summary.sortOrder = sortOrder;
                categories.add(summary);
                sortOrder += 10;
            }
        }
        return categories;
    }

    @AuraEnabled
    public static Id saveBlockCategory(String categoryName) {
        assertCategoryWriteAccess();
        String name = String.isBlank(categoryName) ? null : categoryName.trim();
        if (String.isBlank(name)) {
            throw new AuraHandledException('Category name is required.');
        }
        String categoryKey = normalizeKey(name);
        if (String.isBlank(categoryKey)) {
            throw new AuraHandledException('Category name must include at least one letter or number.');
        }
        List<CO_Categories__c> existing = [
            SELECT Id
            FROM CO_Categories__c
            WHERE T_Category_Key__c = :categoryKey OR Name = :name
            WITH USER_MODE
            LIMIT 1
        ];
        CO_Categories__c category = existing.isEmpty()
            ? new CO_Categories__c(T_Category_Key__c = categoryKey)
            : new CO_Categories__c(Id = existing[0].Id, T_Category_Key__c = categoryKey);
        category.Name = name;
        if (category.Id == null) {
            category.C_Sort_Order__c = nextCategorySortOrder();
        }
        AccessType accessType = category.Id == null ? AccessType.CREATABLE : AccessType.UPDATABLE;
        category = (CO_Categories__c)Security.stripInaccessible(accessType, new List<SObject>{ category }).getRecords()[0];
        upsert category;
        return category.Id;
    }

    @AuraEnabled
    public static void deleteBlockCategory(String categoryName) {
        assertCategoryDeleteAccess();
        String name = String.isBlank(categoryName) ? null : categoryName.trim();
        if (String.isBlank(name)) {
            throw new AuraHandledException('Select a category to delete.');
        }
        String categoryKey = normalizeKey(name);
        List<CO_Categories__c> categories = [
            SELECT Id, Name, T_Category_Key__c
            FROM CO_Categories__c
            WHERE T_Category_Key__c = :categoryKey OR Name = :name
            WITH USER_MODE
        ];
        if (categories.isEmpty()) {
            return;
        }
        Set<Id> categoryIds = new Set<Id>();
        for (CO_Categories__c category : categories) {
            categoryIds.add(category.Id);
        }
        Integer blockCount = [
            SELECT COUNT()
            FROM CO_Blocks__c
            WHERE C_Category__c IN :categoryIds
            WITH USER_MODE
        ];
        if (blockCount > 0) {
            throw new AuraHandledException('This category is used by ' + blockCount + ' block' + (blockCount == 1 ? '' : 's') + '. Move or delete those blocks before deleting the category.');
        }
        delete categories;
    }

    @AuraEnabled
    public static void deleteSection(Id sectionId) {
        assertBlockDeleteAccess();
        if (sectionId == null) {
            throw new AuraHandledException('Select a block to delete.');
        }
        List<CO_Blocks__c> blocks = [
            SELECT Id
            FROM CO_Blocks__c
            WHERE Id = :sectionId
            WITH USER_MODE
            LIMIT 1
        ];
        if (!blocks.isEmpty()) {
            delete blocks;
        }
    }

    @AuraEnabled
    public static List<AsUgoContentGeneratorDTOs.TrustedSiteSummary> listTrustedSiteUrls() {
        List<AsUgoContentGeneratorDTOs.TrustedSiteSummary> trustedSites = new List<AsUgoContentGeneratorDTOs.TrustedSiteSummary>();
        try {
            for (SObject site : Database.query('SELECT EndpointUrl, Context, IsApplicableToConnectSrc, IsApplicableToFrameSrc, IsApplicableToImgSrc, IsApplicableToStyleSrc, IsApplicableToFontSrc, IsApplicableToMediaSrc FROM CspTrustedSite WHERE IsActive = true')) {
                String endpointUrl = String.valueOf(site.get('EndpointUrl'));
                if (!String.isBlank(endpointUrl)) {
                    AsUgoContentGeneratorDTOs.TrustedSiteSummary summary = new AsUgoContentGeneratorDTOs.TrustedSiteSummary();
                    summary.endpointUrl = endpointUrl;
                    summary.context = String.valueOf(site.get('Context'));
                    summary.isApplicableToConnectSrc = Boolean.valueOf(String.valueOf(site.get('IsApplicableToConnectSrc')));
                    summary.isApplicableToFrameSrc = Boolean.valueOf(String.valueOf(site.get('IsApplicableToFrameSrc')));
                    summary.isApplicableToImgSrc = Boolean.valueOf(String.valueOf(site.get('IsApplicableToImgSrc')));
                    summary.isApplicableToStyleSrc = Boolean.valueOf(String.valueOf(site.get('IsApplicableToStyleSrc')));
                    summary.isApplicableToFontSrc = Boolean.valueOf(String.valueOf(site.get('IsApplicableToFontSrc')));
                    summary.isApplicableToMediaSrc = Boolean.valueOf(String.valueOf(site.get('IsApplicableToMediaSrc')));
                    trustedSites.add(summary);
                }
            }
        } catch (Exception ex) {
            throw new AuraHandledException('Trusted URL settings could not be checked: ' + ex.getMessage());
        }
        return trustedSites;
    }

    @AuraEnabled(cacheable=true)
    public static AsUgoContentGeneratorDTOs.HomeSummary getHomeSummary() {
        assertSummaryReadAccess();
        AsUgoContentGeneratorDTOs.HomeSummary summary = new AsUgoContentGeneratorDTOs.HomeSummary();

        for (CO_Brands__c brand : [SELECT Name, C_Status__c, C_Is_Default__c FROM CO_Brands__c WITH USER_MODE]) {
            summary.totalBrands++;
            if (brand.C_Is_Default__c == true) {
                summary.defaultBrandName = brand.Name;
            }
            if (brand.C_Status__c == 'Active') {
                summary.activeBrands++;
            } else if (brand.C_Status__c == 'Draft') {
                summary.draftBrands++;
            } else if (brand.C_Status__c == 'Archived') {
                summary.archivedBrands++;
            }
        }

        for (CO_Blocks__c block : [SELECT C_Status__c, C_Channel_Availability__c FROM CO_Blocks__c WITH USER_MODE]) {
            summary.totalBlocks++;
            if (block.C_Status__c == 'Active') {
                summary.activeBlocks++;
            } else if (block.C_Status__c == 'Draft') {
                summary.draftBlocks++;
            } else if (block.C_Status__c == 'Archived') {
                summary.archivedBlocks++;
            }
            if (block.C_Channel_Availability__c == 'Email') {
                summary.emailOnlyBlocks++;
            } else if (block.C_Channel_Availability__c == 'Landing') {
                summary.landingOnlyBlocks++;
            } else if (block.C_Channel_Availability__c == 'Both') {
                summary.sharedBlocks++;
            }
        }
        return summary;
    }

    private static AsUgoContentGeneratorDTOs.GenerateRequest parseGenerateRequest(String requestJson) {
        AsUgoContentGeneratorDTOs.GenerateRequest request = String.isBlank(requestJson)
            ? new AsUgoContentGeneratorDTOs.GenerateRequest()
            : (AsUgoContentGeneratorDTOs.GenerateRequest)JSON.deserialize(requestJson, AsUgoContentGeneratorDTOs.GenerateRequest.class);
        if (String.isBlank(request.blockKey) && !String.isBlank(request.sectionKey)) {
            request.blockKey = request.sectionKey;
        }
        return request;
    }

    private static AsUgoContentGeneratorDTOs.BrandSummary toBrandSummary(CO_Brands__c brand) {
        AsUgoContentGeneratorDTOs.BrandSummary summary = new AsUgoContentGeneratorDTOs.BrandSummary();
        summary.id = brand.Id;
        summary.name = brand.Name;
        summary.brandKey = brand.T_Brand_Key__c;
        summary.status = brand.C_Status__c;
        summary.isDefault = brand.C_Is_Default__c;
        summary.primaryColor = brand.C_Primary_Color__c;
        summary.secondaryColor = brand.C_Secondary_Color__c;
        summary.backgroundColor = brand.C_Background_Color__c;
        summary.generalBackgroundColor = brand.C_General_Background_Color__c;
        summary.textColor = brand.C_Text_Color__c;
        summary.linkColor = brand.C_Link_Color__c;
        summary.labelTextColor = brand.C_Label_Text_Color__c;
        summary.labelFontSize = brand.C_Label_Font_Size__c;
        summary.buttonColor = brand.C_CTA_Button_Color__c;
        summary.buttonTextColor = brand.C_CTA_Button_Text_Color__c;
        summary.borderRadius = brand.C_CTA_Border_Radius__c;
        summary.ctaButtonColor = brand.C_CTA_Button_Color__c;
        summary.ctaButtonTextColor = brand.C_CTA_Button_Text_Color__c;
        summary.ctaBorderColor = brand.C_CTA_Border_Color__c;
        summary.ctaBorderWidth = brand.C_CTA_Border_Width__c;
        summary.ctaBorderRadius = brand.C_CTA_Border_Radius__c;
        summary.secondaryCtaButtonColor = brand.C_Secondary_CTA_Button_Color__c;
        summary.secondaryCtaButtonTextColor = brand.C_Secondary_CTA_Button_Text_Color__c;
        summary.secondaryCtaBorderColor = brand.C_Secondary_CTA_Border_Color__c;
        summary.secondaryCtaBorderWidth = brand.C_Secondary_CTA_Border_Width__c;
        summary.secondaryCtaBorderRadius = brand.C_Secondary_CTA_Border_Radius__c;
        summary.secondaryCtaFontSize = brand.C_Secondary_CTA_Font_Size__c;
        summary.tertiaryCtaButtonColor = brand.C_Tertiary_CTA_Button_Color__c;
        summary.tertiaryCtaButtonTextColor = brand.C_Tertiary_CTA_Button_Text_Color__c;
        summary.tertiaryCtaBorderColor = brand.C_Tertiary_CTA_Border_Color__c;
        summary.tertiaryCtaBorderWidth = brand.C_Tertiary_CTA_Border_Width__c;
        summary.tertiaryCtaBorderRadius = brand.C_Tertiary_CTA_Border_Radius__c;
        summary.tertiaryCtaFontSize = brand.C_Tertiary_CTA_Font_Size__c;
        summary.fontFamily = brand.C_Font_Family__c;
        summary.fontStylesheetUrl = brand.C_Font_Stylesheet_Url__c;
        summary.secondaryFontFamily = brand.C_Secondary_Font_Family__c;
        summary.headingFontFamily = brand.C_Heading_Font_Family__c;
        summary.bodyFontFamily = brand.C_Body_Font_Family__c;
        summary.bodyFontSize = brand.C_Body_Font_Size__c;
        summary.paragraphFontSize = brand.C_Paragraph_Font_Size__c;
        summary.linkFontSize = brand.C_Link_Font_Size__c;
        summary.ctaFontSize = brand.C_CTA_Font_Size__c;
        summary.footerFontSize = brand.C_Paragraph_Font_Size__c;
        summary.h1FontSize = brand.C_H1_Font_Size__c;
        summary.h1Color = brand.C_H1_Color__c;
        summary.h2FontSize = brand.C_H2_Font_Size__c;
        summary.h2Color = brand.C_H2_Color__c;
        summary.h3FontSize = brand.C_H3_Font_Size__c;
        summary.h3Color = brand.C_H3_Color__c;
        summary.logoUrl = brand.C_Logo_Url__c;
        summary.logoAltText = brand.C_Logo_Alt_Text__c;
        summary.viewOnlineLink = brand.C_View_Online_Link__c;
        summary.unsubscribeLink = brand.C_Unsubscribe_Link__c;
        summary.preferenceCentreLink = brand.C_Preference_Centre_Link__c;
        summary.variablesJson = brand.T_Variables_JSON__c;
        summary.description = brand.C_Description__c;
        return summary;
    }

    private static AsUgoContentGeneratorDTOs.CategorySummary toCategorySummary(CO_Categories__c category) {
        AsUgoContentGeneratorDTOs.CategorySummary summary = new AsUgoContentGeneratorDTOs.CategorySummary();
        summary.id = category.Id;
        summary.name = category.Name;
        summary.categoryKey = category.T_Category_Key__c;
        summary.sortOrder = category.C_Sort_Order__c;
        return summary;
    }

    private static Map<Id, Integer> blockCountsByCategory() {
        Map<Id, Integer> countsById = new Map<Id, Integer>();
        for (AggregateResult result : [
            SELECT C_Category__c categoryId, COUNT(Id) blockCount
            FROM CO_Blocks__c
            WHERE C_Category__c != null
            WITH USER_MODE
            GROUP BY C_Category__c
        ]) {
            Id categoryId = (Id)result.get('categoryId');
            if (categoryId != null) {
                countsById.put(categoryId, Integer.valueOf(String.valueOf(result.get('blockCount'))));
            }
        }
        return countsById;
    }

    private static Decimal nextCategorySortOrder() {
        Decimal nextSortOrder = 10;
        for (AggregateResult result : [SELECT MAX(C_Sort_Order__c) maxSortOrder FROM CO_Categories__c WITH USER_MODE]) {
            Decimal maxSortOrder = (Decimal)result.get('maxSortOrder');
            if (maxSortOrder != null) {
                nextSortOrder = maxSortOrder + 10;
            }
        }
        return nextSortOrder;
    }

    private static String normalizeKey(String value) {
        return String.isBlank(value) ? null : value.trim().toLowerCase().replaceAll('[^a-z0-9_]+', '_').replaceAll('_+', '_').replaceAll('^_|_$', '');
    }

    private static void assertSummaryReadAccess() {
        if (!Schema.sObjectType.CO_Brands__c.isAccessible() || !Schema.sObjectType.CO_Blocks__c.isAccessible()) {
            throw new SecurityException('Read access to Content Generator data is required.');
        }
    }

    private static void assertCategoryReadAccess() {
        if (!Schema.sObjectType.CO_Categories__c.isAccessible() || !Schema.sObjectType.CO_Blocks__c.isAccessible()) {
            throw new SecurityException('Read access to Content Generator block categories is required.');
        }
    }

    private static void assertCategoryWriteAccess() {
        if (!Schema.sObjectType.CO_Categories__c.isCreateable() || !Schema.sObjectType.CO_Categories__c.isUpdateable()) {
            throw new SecurityException('Write access to Content Generator block categories is required.');
        }
    }

    private static void assertCategoryDeleteAccess() {
        if (!Schema.sObjectType.CO_Categories__c.isDeletable() || !Schema.sObjectType.CO_Blocks__c.isAccessible()) {
            throw new SecurityException('Delete access to Content Generator block categories is required.');
        }
    }

    private static void assertBlockDeleteAccess() {
        if (!Schema.sObjectType.CO_Blocks__c.isDeletable()) {
            throw new SecurityException('Delete access to Content Generator blocks is required.');
        }
    }
}