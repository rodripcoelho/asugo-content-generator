public with sharing class AsUgoContentGeneratorBlockRepository {
    public class BlockBundle {
        public CO_Blocks__c block;
        public List<AsUgoContentGeneratorDTOs.FieldDefinition> fields = new List<AsUgoContentGeneratorDTOs.FieldDefinition>();
    }

    public static BlockBundle getBundle(String blockKey, String channel, Boolean adminMode) {
        if (String.isBlank(blockKey)) {
            return null;
        }
        String normalized = normalizeChannel(channel);
        List<CO_Blocks__c> rows;
        if (adminMode == true) {
            rows = [
                SELECT Id, Name, T_Block_Key__c, C_Status__c, C_Category__c, C_Category__r.Name,
                       C_Channel_Availability__c, C_Description__c, C_Sort_Order__c, C_Preview_Image_Url__c,
                       C_Brand_Availability__c, T_Selected_Brand_Keys__c, C_Default_Output_Name__c,
                       C_Html_Template__c, C_Preview_Template__c, T_Default_Values_JSON__c,
                       T_Field_Definitions_JSON__c, C_Agentforce_Enabled__c
                FROM CO_Blocks__c
                WHERE T_Block_Key__c = :blockKey
                WITH USER_MODE
                LIMIT 1
            ];
        } else {
            rows = [
                SELECT Id, Name, T_Block_Key__c, C_Status__c, C_Category__c, C_Category__r.Name,
                       C_Channel_Availability__c, C_Description__c, C_Sort_Order__c, C_Preview_Image_Url__c,
                       C_Brand_Availability__c, T_Selected_Brand_Keys__c, C_Default_Output_Name__c,
                       C_Html_Template__c, C_Preview_Template__c, T_Default_Values_JSON__c,
                       T_Field_Definitions_JSON__c, C_Agentforce_Enabled__c
                FROM CO_Blocks__c
                WHERE T_Block_Key__c = :blockKey
                AND C_Status__c = 'Active'
                AND (C_Channel_Availability__c = :normalized OR C_Channel_Availability__c = 'Both')
                WITH USER_MODE
                LIMIT 1
            ];
        }
        if (rows.isEmpty()) {
            return null;
        }
        BlockBundle bundle = new BlockBundle();
        bundle.block = rows[0];
        bundle.fields = parseFieldDefinitions(rows[0].T_Field_Definitions_JSON__c);
        return bundle;
    }

    public static List<AsUgoContentGeneratorDTOs.SectionSummary> listBlocks(String channel, Boolean adminMode) {
        String normalized = normalizeChannel(channel);
        List<CO_Blocks__c> rows;
        if (adminMode == true) {
            rows = [
                SELECT Id, Name, T_Block_Key__c, C_Status__c, C_Category__c, C_Category__r.Name,
                       C_Channel_Availability__c, C_Description__c, C_Sort_Order__c, C_Preview_Image_Url__c,
                       C_Brand_Availability__c, T_Selected_Brand_Keys__c, C_Agentforce_Enabled__c
                FROM CO_Blocks__c
                WITH USER_MODE
                ORDER BY C_Sort_Order__c ASC NULLS LAST, Name ASC
            ];
        } else {
            rows = [
                SELECT Id, Name, T_Block_Key__c, C_Status__c, C_Category__c, C_Category__r.Name,
                       C_Channel_Availability__c, C_Description__c, C_Sort_Order__c, C_Preview_Image_Url__c,
                       C_Brand_Availability__c, T_Selected_Brand_Keys__c, C_Agentforce_Enabled__c
                FROM CO_Blocks__c
                WHERE C_Status__c = 'Active'
                AND (C_Channel_Availability__c = :normalized OR C_Channel_Availability__c = 'Both')
                WITH USER_MODE
                ORDER BY C_Sort_Order__c ASC NULLS LAST, Name ASC
            ];
        }
        List<AsUgoContentGeneratorDTOs.SectionSummary> summaries = new List<AsUgoContentGeneratorDTOs.SectionSummary>();
        for (CO_Blocks__c row : rows) {
            summaries.add(toSummary(row));
        }
        return summaries;
    }

    public static List<AsUgoContentGeneratorDTOs.FieldDefinition> parseFieldDefinitions(String jsonText) {
        List<AsUgoContentGeneratorDTOs.FieldDefinition> fields = new List<AsUgoContentGeneratorDTOs.FieldDefinition>();
        if (String.isBlank(jsonText)) {
            return fields;
        }
        Object parsed = JSON.deserializeUntyped(jsonText);
        if (!(parsed instanceof List<Object>)) {
            return fields;
        }
        for (Object item : (List<Object>)parsed) {
            if (!(item instanceof Map<String, Object>)) {
                continue;
            }
            Map<String, Object> row = (Map<String, Object>)item;
            if (row.containsKey('active') && boolValue(row.get('active')) == false) {
                continue;
            }
            AsUgoContentGeneratorDTOs.FieldDefinition field = new AsUgoContentGeneratorDTOs.FieldDefinition();
            field.fieldKey = stringValue(firstPresent(row, new List<String>{ 'key', 'fieldKey', 'T_Field_Key__c' }));
            field.label = stringValue(firstPresent(row, new List<String>{ 'label', 'C_Label__c' }));
            field.fieldType = stringValue(firstPresent(row, new List<String>{ 'type', 'fieldType', 'C_Field_Type__c' }));
            field.required = boolValue(firstPresent(row, new List<String>{ 'required', 'C_Is_Required__c' }));
            field.defaultValue = stringValue(firstPresent(row, new List<String>{ 'defaultValue', 'C_Default_Value__c' }));
            field.placeholder = stringValue(firstPresent(row, new List<String>{ 'placeholder', 'C_Placeholder__c' }));
            field.helpText = stringValue(firstPresent(row, new List<String>{ 'helpText', 'C_Help_Text__c' }));
            field.picklistValuesJson = stringValue(firstPresent(row, new List<String>{ 'picklistValues', 'picklistValuesJson', 'T_Picklist_Values_JSON__c' }));
            field.validationPattern = stringValue(firstPresent(row, new List<String>{ 'validationPattern', 'T_Validation_Pattern__c' }));
            field.validationMessage = stringValue(firstPresent(row, new List<String>{ 'validationMessage', 'C_Validation_Message__c' }));
            field.maxLength = decimalValue(firstPresent(row, new List<String>{ 'maxLength', 'C_Max_Length__c' }));
            field.sortOrder = decimalValue(firstPresent(row, new List<String>{ 'sortOrder', 'C_Sort_Order__c' }));
            if (!String.isBlank(field.fieldKey)) {
                fields.add(field);
            }
        }
        fields.sort(new FieldSort());
        return fields;
    }

    public static AsUgoContentGeneratorDTOs.SectionDetail toDetail(BlockBundle bundle) {
        if (bundle == null || bundle.block == null) {
            return null;
        }
        AsUgoContentGeneratorDTOs.SectionDetail detail = new AsUgoContentGeneratorDTOs.SectionDetail();
        detail.section = toSummary(bundle.block);
        detail.htmlTemplate = bundle.block.C_Html_Template__c;
        detail.previewTemplate = bundle.block.C_Preview_Template__c;
        detail.defaultValuesJson = bundle.block.T_Default_Values_JSON__c;
        detail.fieldDefinitionsJson = bundle.block.T_Field_Definitions_JSON__c;
        detail.emailSafe = bundle.block.C_Channel_Availability__c == 'Email' || bundle.block.C_Channel_Availability__c == 'Both';
        detail.landingSafe = bundle.block.C_Channel_Availability__c == 'Landing' || bundle.block.C_Channel_Availability__c == 'Both';
        detail.agentforceEnabled = bundle.block.C_Agentforce_Enabled__c;
        detail.fields = bundle.fields;
        return detail;
    }

    public static AsUgoContentGeneratorDTOs.SectionSummary toSummary(CO_Blocks__c row) {
        AsUgoContentGeneratorDTOs.SectionSummary summary = new AsUgoContentGeneratorDTOs.SectionSummary();
        summary.agentforceEnabled = row.C_Agentforce_Enabled__c;
        summary.brandAvailability = String.isBlank(row.C_Brand_Availability__c) ? 'All' : row.C_Brand_Availability__c;
        summary.category = row.C_Category__r == null ? null : row.C_Category__r.Name;
        summary.categoryId = row.C_Category__c;
        summary.channelAvailability = row.C_Channel_Availability__c;
        summary.description = row.C_Description__c;
        summary.id = row.Id;
        summary.name = row.Name;
        summary.previewImageUrl = row.C_Preview_Image_Url__c;
        summary.sectionKey = row.T_Block_Key__c;
        summary.selectedBrandKeys = row.T_Selected_Brand_Keys__c;
        summary.sortOrder = row.C_Sort_Order__c;
        summary.status = row.C_Status__c;
        return summary;
    }

    public static String normalizeChannel(String channel) {
        if (String.isBlank(channel)) {
            return 'Email';
        }
        return channel.equalsIgnoreCase('Landing') || channel.equalsIgnoreCase('Landing Page') ? 'Landing' : 'Email';
    }

    private static Object firstPresent(Map<String, Object> row, List<String> keys) {
        for (String key : keys) {
            if (row.containsKey(key)) {
                return row.get(key);
            }
        }
        return null;
    }

    private static Boolean boolValue(Object value) {
        if (value == null) {
            return false;
        }
        if (value instanceof Boolean) {
            return (Boolean)value;
        }
        return 'true'.equalsIgnoreCase(String.valueOf(value)) || String.valueOf(value) == '1';
    }

    private static Decimal decimalValue(Object value) {
        if (value == null || String.isBlank(String.valueOf(value))) {
            return null;
        }
        try {
            return Decimal.valueOf(String.valueOf(value));
        } catch (Exception ignored) {
            return null;
        }
    }

    private static String stringValue(Object value) {
        return value == null ? null : String.valueOf(value);
    }

    private class FieldSort implements Comparator<AsUgoContentGeneratorDTOs.FieldDefinition> {
        public Integer compare(AsUgoContentGeneratorDTOs.FieldDefinition left, AsUgoContentGeneratorDTOs.FieldDefinition right) {
            Decimal leftOrder = left.sortOrder == null ? 999999 : left.sortOrder;
            Decimal rightOrder = right.sortOrder == null ? 999999 : right.sortOrder;
            if (leftOrder == rightOrder) {
                return String.valueOf(left.label).compareTo(String.valueOf(right.label));
            }
            return leftOrder < rightOrder ? -1 : 1;
        }
    }
}