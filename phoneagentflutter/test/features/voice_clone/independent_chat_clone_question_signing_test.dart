import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/network/account_api.dart';
import 'package:phone_agent/core/network/signing/c1_transport.dart';
import 'package:phone_agent/core/network/signing/c1_request_signer.dart';
import 'package:phone_agent/features/voice_clone/data/api_chat_clone_questions.dart';

import 'independent_chat_clone_signing_test.dart' show Wire;
import 'chat_clone_questions_api_test.dart' show bank;

class QuestionWire extends Wire {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    final bytes = <int>[];
    if (stream != null) {
      await for (final chunk in stream) {
        bytes.addAll(chunk);
      }
    }
    bodies.add(bytes);
    return ResponseBody.fromString(
      jsonEncode({'code': '000000', 'data': bank()}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  test(
    'actual question GET signs full SDK path plus model query and empty body',
    () async {
      final wire = QuestionWire();
      final api = AccountApi(
        AppConfig.parse(
          environment: 'dev',
          apiBaseUrl: 'https://agent.invalid/aiassistant-api/',
          sdkApiBaseUrl: 'https://sdk.invalid/aiassistant-sdk-api/',
        ),
        wire,
        client: Dio()..httpClientAdapter = wire,
        signing: C1Transport(wire),
      );
      try {
        await ApiChatCloneQuestions(api).load('model-1');
        final request = wire.requests.single;
        final h = request.headers;
        expect(request.method, 'GET');
        expect(
          request.uri.path,
          '/aiassistant-sdk-api/api/account/settings/voice-clone/drama-demo/questions',
        );
        expect(request.uri.queryParameters, {'modelId': 'model-1'});
        expect(wire.bodies.single, isEmpty);
        expect(h['Authorization'], 'Bearer synthetic-token');
        String signature(Uri uri) => C1RequestSigner.sign(
          method: 'GET',
          uri: uri,
          requestId: h['X-Reqid'] as String,
          timestamp: int.parse(h['X-Timestamp'] as String),
          deviceId: h['X-Udid'] as String,
          apiKey: h['X-Api-Key'] as String,
          secret: 'test-secret',
          clientContext: h['X-Client-Context'] as String,
          accessToken: 'synthetic-token',
          body: wire.bodies.single,
        );
        expect(h['X-Sign'], signature(request.uri));
        expect(
          h['X-Sign'],
          isNot(signature(request.uri.replace(query: 'modelId=other'))),
        );
        expect(
          h['X-Sign'],
          isNot(
            signature(
              request.uri.replace(
                path: '/api/account/settings/voice-clone/drama-demo/questions',
              ),
            ),
          ),
        );
      } finally {
        api.close();
      }
    },
  );
}
