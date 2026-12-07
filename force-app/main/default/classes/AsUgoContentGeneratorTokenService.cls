public inherited sharing class AsUgoContentGeneratorTokenService {
    private static final Pattern TOKEN_PATTERN = Pattern.compile('\\{\\{\\s*([a-zA-Z0-9_]+)\\.([a-zA-Z0-9_]+)\\s*\\}\\}');

    public static String render(String template, Map<String, Map<String, String>> scopes, List<AsUgoContentGeneratorDTOs.Message> errors) {
        if (String.isBlank(template)) {
            return '';
        }
        Matcher matcher = TOKEN_PATTERN.matcher(template);
        String output = template;
        Set<String> missing = new Set<String>();
        while (matcher.find()) {
            String scope = matcher.group(1);
            String key = matcher.group(2);
            Map<String, String> values = scopes == null ? null : scopes.get(scope);
            if (values == null || !values.containsKey(key)) {
                missing.add(scope + '.' + key);
            }
        }
        for (String token : missing) {
            errors.add(new AsUgoContentGeneratorDTOs.Message('TOKEN_NOT_FOUND', 'Token was not found: ' + token, token, 'Error'));
        }
        if (!missing.isEmpty()) {
            return output;
        }
        matcher = TOKEN_PATTERN.matcher(template);
        while (matcher.find()) {
            String scope = matcher.group(1);
            String key = matcher.group(2);
            output = output.replace(matcher.group(0), scopes.get(scope).get(key));
        }
        if (TOKEN_PATTERN.matcher(output).find()) {
            errors.add(new AsUgoContentGeneratorDTOs.Message('UNRESOLVED_TOKEN', 'The rendered output still contains unresolved token syntax.', null, 'Error'));
        }
        return output;
    }
}