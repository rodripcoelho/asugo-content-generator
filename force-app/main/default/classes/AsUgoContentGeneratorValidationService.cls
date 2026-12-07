public inherited sharing class AsUgoContentGeneratorValidationService {
    public class ValidationResult {
        public Map<String, String> tokenValues = new Map<String, String>();
        public Map<String, Object> rawValues = new Map<String, Object>();
    }

    public static ValidationResult normalizeAndValidate(
        List<AsUgoContentGeneratorDTOs.FieldDefinition> definitions,
        Map<String, Object> inputValues,
        Map<String, Object> defaults,
        AsUgoContentGeneratorDTOs.GenerateResponse response
    ) {
        ValidationResult result = new ValidationResult();
        Map<String, Object> inputs = inputValues == null ? new Map<String, Object>() : inputValues;
        Map<String, Object> defaultMap = defaults == null ? new Map<String, Object>() : defaults;

        for (AsUgoContentGeneratorDTOs.FieldDefinition field : definitions == null ? new List<AsUgoContentGeneratorDTOs.FieldDefinition>() : definitions) {
            String key = field.fieldKey;
            if (String.isBlank(key)) {
                continue;
            }
            Object raw = inputs.containsKey(key) ? inputs.get(key) : defaultMap.get(key);
            if ((raw == null || String.isBlank(String.valueOf(raw))) && !String.isBlank(field.defaultValue)) {
                raw = field.defaultValue;
            }

            String label = String.isBlank(field.label) ? key : field.label;
            String value = raw == null ? '' : String.valueOf(raw).trim();
            if (field.required == true && String.isBlank(value)) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('REQUIRED_FIELD_MISSING', label + ' is required.', key, 'Error'));
                result.tokenValues.put(key, '');
                continue;
            }

            if (field.maxLength != null && value.length() > field.maxLength.intValue()) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('FIELD_TOO_LONG', label + ' exceeds the maximum length.', key, 'Error'));
            }

            String typeName = String.isBlank(field.fieldType) ? 'Text' : field.fieldType;
            String tokenValue;
            if (typeName == 'RichText') {
                tokenValue = AsUgoContentHtmlSanitizerService.sanitizeRichText(value);
            } else if (typeName == 'Textarea') {
                tokenValue = AsUgoContentHtmlSanitizerService.formatPlainTextAsHtml(value);
            } else if (typeName == 'Url' || typeName == 'ImageUrl' || typeName == 'VideoUrl') {
                String sanitized = AsUgoContentHtmlSanitizerService.sanitizeUrl(value, true);
                if (!String.isBlank(value) && String.isBlank(sanitized)) {
                    response.errors.add(new AsUgoContentGeneratorDTOs.Message('INVALID_URL', label + ' must be a safe http, https, mailto, tel, relative, or anchor URL.', key, 'Error'));
                }
                tokenValue = sanitized;
            } else if (typeName == 'NavigationElements') {
                tokenValue = formatNavigationElements(value, key, label, response);
            } else if (typeName == 'Color') {
                if (!AsUgoContentHtmlSanitizerService.isValidColor(value)) {
                    response.errors.add(new AsUgoContentGeneratorDTOs.Message('INVALID_COLOR', label + ' must be a hexadecimal color.', key, 'Error'));
                }
                tokenValue = AsUgoContentHtmlSanitizerService.sanitizeCssValue(value);
            } else if (typeName == 'Boolean' || typeName == 'Checkbox') {
                tokenValue = String.valueOf('true'.equalsIgnoreCase(value) || value == '1');
            } else if (typeName == 'Number') {
                if (!String.isBlank(value) && !Pattern.matches('^-?\\d+(\\.\\d+)?$', value)) {
                    response.errors.add(new AsUgoContentGeneratorDTOs.Message('INVALID_NUMBER', label + ' must be numeric.', key, 'Error'));
                }
                tokenValue = AsUgoContentHtmlSanitizerService.escapeHtml(value);
            } else {
                tokenValue = AsUgoContentHtmlSanitizerService.escapeHtml(value);
            }

            if (!String.isBlank(field.validationPattern) && !String.isBlank(value)) {
                try {
                    if (!Pattern.matches(field.validationPattern, value)) {
                        String message = String.isBlank(field.validationMessage) ? label + ' is not valid.' : field.validationMessage;
                        response.errors.add(new AsUgoContentGeneratorDTOs.Message('FIELD_VALIDATION_FAILED', message, key, 'Error'));
                    }
                } catch (Exception ignored) {
                    response.warnings.add(new AsUgoContentGeneratorDTOs.Message('INVALID_VALIDATION_PATTERN', 'Validation pattern is invalid for ' + label + '.', key, 'Warning'));
                }
            }

            result.rawValues.put(key, value);
            result.tokenValues.put(key, tokenValue);
        }
        return result;
    }

    public static Map<String, Object> parseJsonMap(String jsonText) {
        if (String.isBlank(jsonText)) {
            return new Map<String, Object>();
        }
        Object raw = JSON.deserializeUntyped(jsonText);
        if (raw instanceof Map<String, Object>) {
            return (Map<String, Object>)raw;
        }
        return new Map<String, Object>();
    }

    private static String formatNavigationElements(String value, String fieldKey, String label, AsUgoContentGeneratorDTOs.GenerateResponse response) {
        if (String.isBlank(value)) {
            return '';
        }
        List<Object> items = parseNavigationItems(value);
        List<String> links = new List<String>();
        for (Object item : items) {
            Map<String, Object> row = item instanceof Map<String, Object> ? (Map<String, Object>)item : new Map<String, Object>();
            String text = String.valueOf(row.get('label') == null ? '' : row.get('label')).trim();
            String url = String.valueOf(row.get('url') == null ? '' : row.get('url')).trim();
            if (String.isBlank(text) && String.isBlank(url)) {
                continue;
            }
            String safeUrl = AsUgoContentHtmlSanitizerService.sanitizeUrl(url, true);
            if (String.isBlank(text) || String.isBlank(safeUrl)) {
                response.errors.add(new AsUgoContentGeneratorDTOs.Message('INVALID_NAVIGATION_ELEMENT', label + ' needs both link text and a safe URL for every navigation item.', fieldKey, 'Error'));
                continue;
            }
            links.add('<a href="' + safeUrl + '" style="color:inherit;text-decoration:none;margin:0 10px;">' + AsUgoContentHtmlSanitizerService.escapeHtml(text) + '</a>');
        }
        return String.join(links, '');
    }

    private static List<Object> parseNavigationItems(String value) {
        try {
            Object parsed = JSON.deserializeUntyped(value);
            if (parsed instanceof List<Object>) {
                return (List<Object>)parsed;
            }
        } catch (Exception ignored) {
        }
        List<Object> fallback = new List<Object>();
        for (String line : value.split('\\n')) {
            String text = line == null ? '' : line.trim();
            if (String.isBlank(text)) {
                continue;
            }
            Map<String, Object> row = new Map<String, Object>();
            Integer separatorIndex = text.indexOf('|');
            row.put('label', separatorIndex >= 0 ? text.substring(0, separatorIndex).trim() : text);
            row.put('url', separatorIndex >= 0 ? text.substring(separatorIndex + 1).trim() : '');
            fallback.add(row);
        }
        return fallback;
    }
}