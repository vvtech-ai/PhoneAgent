import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/account_api.dart';
import '../../../core/network/account_session.dart';
import '../../../core/network/account_transport_policy.dart';
import '../../../core/network/service_routes.dart';
import '../../../core/network/signing/c1_transport.dart';

/// The signed-out feedback route has no account transport or bearer token.
class GuestFeedbackApi {
  GuestFeedbackApi(
    AppConfig config, {
    required this.signing,
    required this.current,
    Dio? client,
  }) : _routes = ServiceRoutes(config),
       _client = client ?? Dio() {
    _client.options = BaseOptions(
      connectTimeout: AccountTransportPolicy.connectTimeout,
      sendTimeout: AccountTransportPolicy.sendTimeout,
      receiveTimeout: AccountTransportPolicy.receiveTimeout,
      followRedirects: false,
      responseType: ResponseType.json,
      validateStatus: (_) => true,
    );
  }

  final C1Transport signing;
  final bool Function() current;
  final ServiceRoutes _routes;
  final Dio _client;
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _client.close(force: true);
  }

  Future<Object?> submit(FormData form) async {
    _requireCurrent();
    final uri = _routes.resolve('api/feedback/guest');
    final (body, headers) = await signing.prepare(
      uri,
      service: ApiService.sdk,
      method: 'POST',
      token: '',
      body: form,
    );
    _requireCurrent();
    try {
      final response = await _client.postUri<Object?>(
        uri,
        data: body,
        options: Options(headers: headers),
      );
      _requireCurrent();
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) throw ApiFailure.rejected;
      return AccountApi.unwrap(response.data);
    } on DioException {
      _requireCurrent();
      throw ApiFailure.network;
    }
  }

  void _requireCurrent() {
    if (_closed || !current()) throw ApiFailure.sessionChanged;
  }
}
