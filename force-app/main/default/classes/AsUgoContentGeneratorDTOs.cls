public inherited sharing class AsUgoContentGeneratorDTOs {
    public class Message {
        @AuraEnabled public String code;
        @AuraEnabled public String message;
        @AuraEnabled public String fieldKey;
        @AuraEnabled public String severity;

        public Message() {}

        public Message(String code, String message, String fieldKey, String severity) {
            this.code = code;
            this.message = message;
            this.fieldKey = fieldKey;
            this.severity = severity;
        }
    }

    public class GenerateRequest {
        @AuraEnabled public String brandKey;
        @AuraEnabled public String blockKey;
        @AuraEnabled public String channel;
        @AuraEnabled public String fieldsJson;
        @AuraEnabled public String outputName;
        @AuraEnabled public Boolean persist;
        @AuraEnabled public String sectionKey;
        @AuraEnabled public String sectionVersionKey;
        @AuraEnabled public String source;
    }

    public class GenerateResponse {
        @AuraEnabled public List<Message> errors = new List<Message>();
        @AuraEnabled public Id generatedContentId;
        @AuraEnabled public String generatedKey;
        @AuraEnabled public String generatedHtml;
        @AuraEnabled public String previewHtml;
        @AuraEnabled public Boolean success = false;
        @AuraEnabled public List<Message> warnings = new List<Message>();
    }

    public class BrandSummary {
        @AuraEnabled public String backgroundColor;
        @AuraEnabled public String bodyFontFamily;
        @AuraEnabled public String bodyFontSize;
        @AuraEnabled public String borderRadius;
        @AuraEnabled public String brandKey;
        @AuraEnabled public String buttonColor;
        @AuraEnabled public String buttonTextColor;
        @AuraEnabled public String ctaBorderColor;
        @AuraEnabled public String ctaBorderRadius;
        @AuraEnabled public String ctaBorderWidth;
        @AuraEnabled public String ctaButtonColor;
        @AuraEnabled public String ctaButtonTextColor;
        @AuraEnabled public String ctaFontSize;
        @AuraEnabled public String description;
        @AuraEnabled public String fontFamily;
        @AuraEnabled public String fontStylesheetUrl;
        @AuraEnabled public String footerFontSize;
        @AuraEnabled public String generalBackgroundColor;
        @AuraEnabled public String h1Color;
        @AuraEnabled public String h1FontSize;
        @AuraEnabled public String h2Color;
        @AuraEnabled public String h2FontSize;
        @AuraEnabled public String h3Color;
        @AuraEnabled public String h3FontSize;
        @AuraEnabled public String headingFontFamily;
        @AuraEnabled public Id id;
        @AuraEnabled public Boolean isDefault;
        @AuraEnabled public String labelFontSize;
        @AuraEnabled public String labelTextColor;
        @AuraEnabled public String linkColor;
        @AuraEnabled public String linkFontSize;
        @AuraEnabled public String logoAltText;
        @AuraEnabled public String logoUrl;
        @AuraEnabled public String name;
        @AuraEnabled public String paragraphFontSize;
        @AuraEnabled public String preferenceCentreLink;
        @AuraEnabled public String primaryColor;
        @AuraEnabled public String secondaryColor;
        @AuraEnabled public String secondaryCtaBorderColor;
        @AuraEnabled public String secondaryCtaBorderRadius;
        @AuraEnabled public String secondaryCtaBorderWidth;
        @AuraEnabled public String secondaryCtaButtonColor;
        @AuraEnabled public String secondaryCtaButtonTextColor;
        @AuraEnabled public String secondaryCtaFontSize;
        @AuraEnabled public String secondaryFontFamily;
        @AuraEnabled public String socialLinksJson;
        @AuraEnabled public String status;
        @AuraEnabled public String tertiaryCtaBorderColor;
        @AuraEnabled public String tertiaryCtaBorderRadius;
        @AuraEnabled public String tertiaryCtaBorderWidth;
        @AuraEnabled public String tertiaryCtaButtonColor;
        @AuraEnabled public String tertiaryCtaButtonTextColor;
        @AuraEnabled public String tertiaryCtaFontSize;
        @AuraEnabled public String textColor;
        @AuraEnabled public String unsubscribeLink;
        @AuraEnabled public String variablesJson;
        @AuraEnabled public String viewOnlineLink;
    }

    public class FieldDefinition {
        @AuraEnabled public String defaultValue;
        @AuraEnabled public String fieldKey;
        @AuraEnabled public String fieldType;
        @AuraEnabled public String helpText;
        @AuraEnabled public Id id;
        @AuraEnabled public String label;
        @AuraEnabled public Decimal maxLength;
        @AuraEnabled public String picklistValuesJson;
        @AuraEnabled public String placeholder;
        @AuraEnabled public Boolean required;
        @AuraEnabled public Decimal sortOrder;
        @AuraEnabled public String validationMessage;
        @AuraEnabled public String validationPattern;
    }

    public class SectionSummary {
        @AuraEnabled public Boolean agentforceEnabled;
        @AuraEnabled public String brandAvailability;
        @AuraEnabled public String category;
        @AuraEnabled public Id categoryId;
        @AuraEnabled public String channelAvailability;
        @AuraEnabled public String description;
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String previewImageUrl;
        @AuraEnabled public String sectionKey;
        @AuraEnabled public String activeVersionKey;
        @AuraEnabled public String selectedBrandKeys;
        @AuraEnabled public Decimal sortOrder;
        @AuraEnabled public String status;
        @AuraEnabled public Decimal versionNumber;
    }

    public class CategorySummary {
        @AuraEnabled public Integer blockCount = 0;
        @AuraEnabled public String categoryKey;
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public Decimal sortOrder;
    }

    public class SectionDetail {
        @AuraEnabled public Boolean agentforceEnabled;
        @AuraEnabled public String defaultValuesJson;
        @AuraEnabled public Boolean emailSafe;
        @AuraEnabled public List<FieldDefinition> fields = new List<FieldDefinition>();
        @AuraEnabled public String fieldDefinitionsJson;
        @AuraEnabled public String htmlTemplate;
        @AuraEnabled public Boolean landingSafe;
        @AuraEnabled public String previewTemplate;
        @AuraEnabled public SectionSummary section;
        @AuraEnabled public Boolean supportsRichText;
        @AuraEnabled public String validationJson;
    }

    public class HomeSummary {
        @AuraEnabled public Integer activeBlocks = 0;
        @AuraEnabled public Integer activeBrands = 0;
        @AuraEnabled public Integer archivedBlocks = 0;
        @AuraEnabled public Integer archivedBrands = 0;
        @AuraEnabled public String defaultBrandName;
        @AuraEnabled public Integer draftBlocks = 0;
        @AuraEnabled public Integer draftBrands = 0;
        @AuraEnabled public Integer emailOnlyBlocks = 0;
        @AuraEnabled public Integer landingOnlyBlocks = 0;
        @AuraEnabled public Integer sharedBlocks = 0;
        @AuraEnabled public Integer totalBlocks = 0;
        @AuraEnabled public Integer totalBrands = 0;
    }

    public class TrustedSiteSummary {
        @AuraEnabled public String context;
        @AuraEnabled public String endpointUrl;
        @AuraEnabled public Boolean isApplicableToConnectSrc;
        @AuraEnabled public Boolean isApplicableToFontSrc;
        @AuraEnabled public Boolean isApplicableToFrameSrc;
        @AuraEnabled public Boolean isApplicableToImgSrc;
        @AuraEnabled public Boolean isApplicableToMediaSrc;
        @AuraEnabled public Boolean isApplicableToStyleSrc;
    }
}