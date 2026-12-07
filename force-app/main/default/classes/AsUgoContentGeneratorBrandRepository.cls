public with sharing class AsUgoContentGeneratorBrandRepository {
    public static CO_Brands__c getBrandByKey(String brandKey) {
        if (String.isBlank(brandKey)) {
            return null;
        }
        List<CO_Brands__c> rows = [
            SELECT Id, Name, T_Brand_Key__c, C_Status__c, C_Is_Default__c, C_Primary_Color__c,
                   C_Secondary_Color__c, C_Background_Color__c, C_General_Background_Color__c,
                   C_Text_Color__c, C_Link_Color__c, C_Label_Text_Color__c, C_Label_Font_Size__c,
                   C_CTA_Button_Color__c, C_CTA_Button_Text_Color__c,
                   C_CTA_Border_Color__c, C_CTA_Border_Width__c, C_CTA_Border_Radius__c,
                   C_Secondary_CTA_Button_Color__c, C_Secondary_CTA_Button_Text_Color__c,
                   C_Secondary_CTA_Border_Color__c, C_Secondary_CTA_Border_Width__c,
                   C_Secondary_CTA_Border_Radius__c, C_Secondary_CTA_Font_Size__c,
                   C_Tertiary_CTA_Button_Color__c, C_Tertiary_CTA_Button_Text_Color__c,
                   C_Tertiary_CTA_Border_Color__c, C_Tertiary_CTA_Border_Width__c,
                   C_Tertiary_CTA_Border_Radius__c, C_Tertiary_CTA_Font_Size__c,
                   C_Font_Family__c, C_Font_Stylesheet_Url__c, C_Secondary_Font_Family__c,
                   C_Heading_Font_Family__c, C_Body_Font_Family__c, C_Body_Font_Size__c,
                   C_Paragraph_Font_Size__c, C_Link_Font_Size__c, C_CTA_Font_Size__c,
                   C_H1_Font_Size__c, C_H1_Color__c, C_H2_Font_Size__c, C_H2_Color__c,
                   C_H3_Font_Size__c, C_H3_Color__c, C_Logo_Url__c, C_Logo_Alt_Text__c,
                   C_View_Online_Link__c, C_Unsubscribe_Link__c, C_Preference_Centre_Link__c,
                   T_Variables_JSON__c, C_Description__c
            FROM CO_Brands__c
            WHERE T_Brand_Key__c = :brandKey AND C_Status__c = 'Active'
            WITH USER_MODE
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    public static CO_Brands__c getDefaultBrand() {
        List<CO_Brands__c> rows = [
            SELECT Id, Name, T_Brand_Key__c, C_Status__c, C_Is_Default__c, C_Primary_Color__c,
                   C_Secondary_Color__c, C_Background_Color__c, C_General_Background_Color__c,
                   C_Text_Color__c, C_Link_Color__c, C_Label_Text_Color__c, C_Label_Font_Size__c,
                   C_CTA_Button_Color__c, C_CTA_Button_Text_Color__c,
                   C_CTA_Border_Color__c, C_CTA_Border_Width__c, C_CTA_Border_Radius__c,
                   C_Secondary_CTA_Button_Color__c, C_Secondary_CTA_Button_Text_Color__c,
                   C_Secondary_CTA_Border_Color__c, C_Secondary_CTA_Border_Width__c,
                   C_Secondary_CTA_Border_Radius__c, C_Secondary_CTA_Font_Size__c,
                   C_Tertiary_CTA_Button_Color__c, C_Tertiary_CTA_Button_Text_Color__c,
                   C_Tertiary_CTA_Border_Color__c, C_Tertiary_CTA_Border_Width__c,
                   C_Tertiary_CTA_Border_Radius__c, C_Tertiary_CTA_Font_Size__c,
                   C_Font_Family__c, C_Font_Stylesheet_Url__c, C_Secondary_Font_Family__c,
                   C_Heading_Font_Family__c, C_Body_Font_Family__c, C_Body_Font_Size__c,
                   C_Paragraph_Font_Size__c, C_Link_Font_Size__c, C_CTA_Font_Size__c,
                   C_H1_Font_Size__c, C_H1_Color__c, C_H2_Font_Size__c, C_H2_Color__c,
                   C_H3_Font_Size__c, C_H3_Color__c, C_Logo_Url__c, C_Logo_Alt_Text__c,
                   C_View_Online_Link__c, C_Unsubscribe_Link__c, C_Preference_Centre_Link__c,
                   T_Variables_JSON__c, C_Description__c
            FROM CO_Brands__c
            WHERE C_Is_Default__c = true AND C_Status__c = 'Active'
            WITH USER_MODE
            LIMIT 1
        ];
        if (!rows.isEmpty()) {
            return rows[0];
        }
        List<CO_Brands__c> fallback = [
            SELECT Id, Name, T_Brand_Key__c, C_Status__c, C_Is_Default__c, C_Primary_Color__c,
                   C_Secondary_Color__c, C_Background_Color__c, C_General_Background_Color__c,
                   C_Text_Color__c, C_Link_Color__c, C_Label_Text_Color__c, C_Label_Font_Size__c,
                   C_CTA_Button_Color__c, C_CTA_Button_Text_Color__c,
                   C_CTA_Border_Color__c, C_CTA_Border_Width__c, C_CTA_Border_Radius__c,
                   C_Secondary_CTA_Button_Color__c, C_Secondary_CTA_Button_Text_Color__c,
                   C_Secondary_CTA_Border_Color__c, C_Secondary_CTA_Border_Width__c,
                   C_Secondary_CTA_Border_Radius__c, C_Secondary_CTA_Font_Size__c,
                   C_Tertiary_CTA_Button_Color__c, C_Tertiary_CTA_Button_Text_Color__c,
                   C_Tertiary_CTA_Border_Color__c, C_Tertiary_CTA_Border_Width__c,
                   C_Tertiary_CTA_Border_Radius__c, C_Tertiary_CTA_Font_Size__c,
                   C_Font_Family__c, C_Font_Stylesheet_Url__c, C_Secondary_Font_Family__c,
                   C_Heading_Font_Family__c, C_Body_Font_Family__c, C_Body_Font_Size__c,
                   C_Paragraph_Font_Size__c, C_Link_Font_Size__c, C_CTA_Font_Size__c,
                   C_H1_Font_Size__c, C_H1_Color__c, C_H2_Font_Size__c, C_H2_Color__c,
                   C_H3_Font_Size__c, C_H3_Color__c, C_Logo_Url__c, C_Logo_Alt_Text__c,
                   C_View_Online_Link__c, C_Unsubscribe_Link__c, C_Preference_Centre_Link__c,
                   T_Variables_JSON__c, C_Description__c
            FROM CO_Brands__c
            WHERE C_Status__c = 'Active'
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT 1
        ];
        return fallback.isEmpty() ? null : fallback[0];
    }

    public static List<CO_Brands__c> listBrands(Boolean includeInactive) {
        String statusFilter = includeInactive == true ? null : 'Active';
        if (statusFilter == null) {
            return [
                SELECT Id, Name, T_Brand_Key__c, C_Status__c, C_Is_Default__c, C_Primary_Color__c,
                       C_Secondary_Color__c, C_Background_Color__c, C_General_Background_Color__c,
                       C_Text_Color__c, C_Link_Color__c, C_Label_Text_Color__c, C_Label_Font_Size__c,
                       C_CTA_Button_Color__c, C_CTA_Button_Text_Color__c,
                       C_CTA_Border_Color__c, C_CTA_Border_Width__c, C_CTA_Border_Radius__c,
                       C_Secondary_CTA_Button_Color__c, C_Secondary_CTA_Button_Text_Color__c,
                       C_Secondary_CTA_Border_Color__c, C_Secondary_CTA_Border_Width__c,
                       C_Secondary_CTA_Border_Radius__c, C_Secondary_CTA_Font_Size__c,
                       C_Tertiary_CTA_Button_Color__c, C_Tertiary_CTA_Button_Text_Color__c,
                       C_Tertiary_CTA_Border_Color__c, C_Tertiary_CTA_Border_Width__c,
                       C_Tertiary_CTA_Border_Radius__c, C_Tertiary_CTA_Font_Size__c,
                       C_Font_Family__c, C_Font_Stylesheet_Url__c, C_Secondary_Font_Family__c,
                       C_Heading_Font_Family__c, C_Body_Font_Family__c, C_Body_Font_Size__c,
                       C_Paragraph_Font_Size__c, C_Link_Font_Size__c, C_CTA_Font_Size__c,
                       C_H1_Font_Size__c, C_H1_Color__c, C_H2_Font_Size__c, C_H2_Color__c,
                       C_H3_Font_Size__c, C_H3_Color__c, C_Logo_Url__c, C_Logo_Alt_Text__c,
                       C_View_Online_Link__c, C_Unsubscribe_Link__c, C_Preference_Centre_Link__c,
                       T_Variables_JSON__c, C_Description__c
                FROM CO_Brands__c
                WITH USER_MODE
                ORDER BY C_Is_Default__c DESC, Name ASC
            ];
        }
        return [
            SELECT Id, Name, T_Brand_Key__c, C_Status__c, C_Is_Default__c, C_Primary_Color__c,
                   C_Secondary_Color__c, C_Background_Color__c, C_General_Background_Color__c,
                   C_Text_Color__c, C_Link_Color__c, C_Label_Text_Color__c, C_Label_Font_Size__c,
                   C_CTA_Button_Color__c, C_CTA_Button_Text_Color__c,
                   C_CTA_Border_Color__c, C_CTA_Border_Width__c, C_CTA_Border_Radius__c,
                   C_Secondary_CTA_Button_Color__c, C_Secondary_CTA_Button_Text_Color__c,
                   C_Secondary_CTA_Border_Color__c, C_Secondary_CTA_Border_Width__c,
                   C_Secondary_CTA_Border_Radius__c, C_Secondary_CTA_Font_Size__c,
                   C_Tertiary_CTA_Button_Color__c, C_Tertiary_CTA_Button_Text_Color__c,
                   C_Tertiary_CTA_Border_Color__c, C_Tertiary_CTA_Border_Width__c,
                   C_Tertiary_CTA_Border_Radius__c, C_Tertiary_CTA_Font_Size__c,
                   C_Font_Family__c, C_Font_Stylesheet_Url__c, C_Secondary_Font_Family__c,
                   C_Heading_Font_Family__c, C_Body_Font_Family__c, C_Body_Font_Size__c,
                   C_Paragraph_Font_Size__c, C_Link_Font_Size__c, C_CTA_Font_Size__c,
                   C_H1_Font_Size__c, C_H1_Color__c, C_H2_Font_Size__c, C_H2_Color__c,
                   C_H3_Font_Size__c, C_H3_Color__c, C_Logo_Url__c, C_Logo_Alt_Text__c,
                   C_View_Online_Link__c, C_Unsubscribe_Link__c, C_Preference_Centre_Link__c,
                   T_Variables_JSON__c, C_Description__c
            FROM CO_Brands__c
            WHERE C_Status__c = :statusFilter
            WITH USER_MODE
            ORDER BY C_Is_Default__c DESC, Name ASC
        ];
    }
}