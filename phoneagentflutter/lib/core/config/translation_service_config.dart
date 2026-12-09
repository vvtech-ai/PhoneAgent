import 'app_config.dart';

/// Endpoints supplied by the application's build configuration.
class TranslationServiceConfig {
  const TranslationServiceConfig(this.endpoints);
  factory TranslationServiceConfig.forEnvironment(
    AppEnvironment environment, {
    String? defaultUrl,
    String? usUrl,
    String? jpUrl,
  }) => TranslationServiceConfig({
    'DEFAULT': defaultUrl ?? '',
    'US': usUrl ?? '',
    'JP': jpUrl ?? '',
  });
  final Map<String, String> endpoints;

  Uri resolve(String region) {
    if (!const {'DEFAULT', 'US', 'JP'}.contains(region)) {
      throw const FormatException('Unknown translation region');
    }
    final selected = endpoints[region]?.trim() ?? '';
    final raw = selected.isEmpty
        ? endpoints['DEFAULT']?.trim() ?? ''
        : selected;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('Invalid translation endpoint');
    }
    return uri.replace(path: '${uri.path.replaceFirst(RegExp(r'/+$'), '')}/');
  }
}
