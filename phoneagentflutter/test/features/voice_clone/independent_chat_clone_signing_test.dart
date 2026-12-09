import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/network/account_api.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/core/network/service_routes.dart';
import 'package:phone_agent/core/network/signing/c1_credentials.dart';
import 'package:phone_agent/core/network/signing/c1_transport.dart';
import 'package:phone_agent/core/network/signing/c1_request_signer.dart';
import 'package:phone_agent/features/voice_clone/data/api_chat_clone_generation.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';

class Wire implements HttpClientAdapter, AccountSession, C1CredentialSource {
  final requests = <RequestOptions>[];
  final bodies = <List<int>>[];
  final services = <ApiService>[];
  @override
  AccountCredentials? credentials = const AccountCredentials(
    'account',
    'synthetic-token',
    1,
  );
  @override
  Future<C1Credentials> read(ApiService s) async {
    services.add(s);
    return const C1Credentials(
      apiKey: 'synthetic',
      secret: 'test-secret',
      deviceId: '33333333-3333-4333-8333-333333333333',
      clientContext: 'e30',
    );
  }

  @override
  Future<bool> replaceToken(AccountCredentials e, String t) async => false;
  @override
  Future<void> rejectSession(AccountCredentials e) async {}
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    requests.add(o);
    final bytes = <int>[];
    if (s != null) {
      await for (final b in s) {
        bytes.addAll(b);
      }
    }
    bodies.add(bytes);
    final body = jsonDecode(utf8.decode(bytes)) as Map;
    return ResponseBody.fromString(
      jsonEncode({
        'code': '000000',
        'data': {
          'batchNo': body['batchNo'],
          'modelId': body['modelId'],
          'status': 'READY',
          'voiceId': 'voice',
          'sampleCount': 1,
        },
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  test('actual wire UTF8 JSON is signed with full SDK path and fresh replay headers', () async {
    final w = Wire();
    final api = AccountApi(
      AppConfig.parse(
        environment: 'dev',
        apiBaseUrl: 'https://agent.invalid/aiassistant-api/',
        sdkApiBaseUrl: 'https://sdk.invalid/aiassistant-sdk-api/',
      ),
      w,
      client: Dio()..httpClientAdapter = w,
      signing: C1Transport(w),
    );
    final g = ApiChatCloneGeneration(
      api,
      readClip: (_) async => pcm16Wav(Uint8List(160000)),
      newBatchNo: () => 'independent-batch',
    );
    final submission = ChatCloneSubmission(
      modelId: '202610210000000321',
      bank: ChatCloneQuestionBank(
        id: 'bank',
        version: 'v1',
        questions: [const ChatCloneQuestion(id: 'q', text: '问题不应上传')],
      ),
      clips: [
        const ChatCloneClip(questionId: 'q', path: 'private', durationMs: 5000),
      ],
    );
    await g.generate(submission);
    await g.generate(submission);
    expect(w.services, [ApiService.sdk, ApiService.sdk]);
    expect(w.bodies.first, w.bodies.last);
    expect(
      w.requests[0].headers['X-Reqid'],
      isNot(w.requests[1].headers['X-Reqid']),
    );
    for (var i = 0; i < 2; i++) {
      final r = w.requests[i], h = r.headers;
      expect(
        r.uri.path,
        '/aiassistant-sdk-api/api/account/settings/voice-clone/drama-demo/batches',
      );
      expect(r.contentType, startsWith('application/json'));
      expect(h['Authorization'], 'Bearer synthetic-token');
      expect(
        h['X-Sign'],
        C1RequestSigner.sign(
          method: 'POST',
          uri: r.uri,
          requestId: h['X-Reqid'] as String,
          timestamp: int.parse(h['X-Timestamp'] as String),
          deviceId: h['X-Udid'] as String,
          apiKey: h['X-Api-Key'] as String,
          secret: 'test-secret',
          clientContext: h['X-Client-Context'] as String,
          accessToken: 'synthetic-token',
          body: w.bodies[i],
        ),
      );
      final body = jsonDecode(utf8.decode(w.bodies[i])) as Map;
      expect(body.containsKey('accountId'), false);
      expect(
        ((body['samples'] as List).first as Map).containsKey('referenceText'),
        false,
      );
    }
    api.close();
  });
}
