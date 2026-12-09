import '../../../core/config/app_config.dart';
import 'invite_link_policy.dart';

/// App entry addresses are platform contracts, independent of API gateway paths.
InviteLinkPolicy invitePolicyFor(AppConfig config, {required bool android}) {
  final environment = config.environment;
  final base = config.apiBaseUri;
  final prod = environment == AppEnvironment.prod;
  final apiHosts = switch (environment) {
    AppEnvironment.dev => {'chakenai-dev.example.invalid', 'agent.example.invalid'},
    AppEnvironment.test => {'chakenai-test.example.invalid', 'agent.example.invalid'},
    AppEnvironment.prod => {
      'invite.example.invalid',
      'web.example.invalid',
      'phoneagent-service.example.invalid',
    },
    _ => <String>{},
  };
  if (base == null ||
      base.scheme != 'https' ||
      (base.hasPort && base.port != 443) ||
      !apiHosts.contains(base.host)) {
    return const InviteLinkPolicy(host: '', path: '', scheme: '');
  }
  if (android) {
    return InviteLinkPolicy(
      host: switch (environment) {
        AppEnvironment.dev => 'chakenai-dev.example.invalid',
        AppEnvironment.test => 'chakenai-test.example.invalid',
        _ => 'invite.example.invalid',
      },
      path: '/aiassistant-api/invite/',
      scheme: switch (environment) {
        AppEnvironment.dev => 'phoneagent-dev',
        AppEnvironment.test => 'phoneagent-test',
        _ => 'phoneagent',
      },
    );
  }
  return InviteLinkPolicy(
    host: switch (environment) {
      AppEnvironment.dev => 'chakenai-dev.example.invalid',
      AppEnvironment.test => 'chakenai-test.example.invalid',
      _ => 'web.example.invalid',
    },
    compatibleWebHosts: prod
        ? const {'invite.example.invalid'}
        : const {'agent.example.invalid'},
    path: '/aiassistant-api/invite/',
    scheme: prod ? 'phoneagent' : 'phoneagent-test',
    universalHost: prod
        ? 'ioslink.example.invalid'
        : 'phoneagent-ioslink.example.invalid',
  );
}
