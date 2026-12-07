public inherited sharing class AsUgoContentHtmlSanitizerService {
    private static final Pattern DANGEROUS_PROTOCOL = Pattern.compile('(?i)^\\s*(javascript|data|vbscript):');
    private static final Pattern SCRIPT_BLOCK = Pattern.compile('(?is)<\\s*script\\b[^>]*>.*?<\\s*/\\s*script\\s*>');
    private static final Pattern SCRIPT_ATTRIBUTES = Pattern.compile('(?i)\\s+on[a-z]+\\s*=\\s*(\"[^\"]*\"|[^\\s>]+)');

    public static String escapeHtml(Object value) {
        if (value == null) {
            return '';
        }
        return String.valueOf(value)
            .replace('&', '&amp;')
            .replace('<', '&lt;')
            .replace('>', '&gt;')
            .replace('"', '&quot;')
            .replace('\'', '&#39;');
    }

    public static String formatPlainTextAsHtml(String value) {
        return escapeHtml(value).replace('\r\n', '\n').replace('\n', '<br/>');
    }

    public static Boolean isValidColor(String value) {
        if (String.isBlank(value)) {
            return true;
        }
        return value == 'transparent' || Pattern.matches('^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$', value.trim());
    }

    public static String sanitizeCssValue(String value) {
        if (String.isBlank(value)) {
            return '';
        }
        String cleaned = value.trim();
        if (cleaned.contains(';') || cleaned.contains('{') || cleaned.contains('}') || cleaned.toLowerCase().contains('expression(')) {
            return '';
        }
        return escapeHtml(cleaned);
    }

    public static String sanitizeRenderedHtml(String html) {
        if (String.isBlank(html)) {
            return '';
        }
        String cleaned = SCRIPT_BLOCK.matcher(html).replaceAll('');
        cleaned = SCRIPT_ATTRIBUTES.matcher(cleaned).replaceAll('');
        cleaned = cleaned.replaceAll('(?i)href\\s*=\\s*[^\\s>]*(javascript|data|vbscript):[^\\s>]*', 'href="#"');
        cleaned = cleaned.replaceAll('(?i)src\\s*=\\s*[^\\s>]*(javascript|data|vbscript):[^\\s>]*', 'src=""');
        return cleaned;
    }

    public static String sanitizeRichText(String html) {
        return sanitizeRenderedHtml(html);
    }

    public static String sanitizeUrl(String value, Boolean allowRelative) {
        if (String.isBlank(value)) {
            return '';
        }
        String url = value.trim();
        if (url.startsWith('{!') && url.endsWith('}')) {
            return escapeHtml(url);
        }
        if (DANGEROUS_PROTOCOL.matcher(url).find()) {
            return '';
        }
        String lower = url.toLowerCase();
        if (lower.startsWith('http://') || lower.startsWith('https://') || lower.startsWith('mailto:') || lower.startsWith('tel:') || lower.startsWith('#')) {
            return escapeHtml(url);
        }
        if (allowRelative && url.startsWith('/')) {
            return escapeHtml(url);
        }
        return '';
    }
}