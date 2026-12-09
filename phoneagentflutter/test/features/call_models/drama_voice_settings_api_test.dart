import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/system_voice_preview_providers.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/network/account_api.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/core/network/signing/c1_transport.dart';
import 'package:phone_agent/core/network/signing/c1_request_signer.dart';
import 'package:phone_agent/features/call_models/data/api_drama_voice_settings.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart'
    show pcm16Wav;

import '../voice_clone/independent_chat_clone_signing_test.dart' show Wire;
import '../../support/shell_fakes.dart';
import 'drama_voice_settings_test.dart' show params, configuration, testModelId;

class _ProfessionalCatalog extends FakeCallModelRepository {
  bool enabled = true;

  @override
  CallModelCatalog get catalog => CallModelCatalog(testModelId, [
    CallModel(
      id: testModelId,
      name: '测试模型',
      description: '',
      available: true,
      active: true,
      supportsProfessionalVoiceClone: enabled,
    ),
  ]);
}

class DramaWire extends Wire {
  String type = 'audio/wav';
  int status = 200;
  Object code = 'AC0005';
  Object? tagData, saveData;
  String readCode = '000000';
  String saveCode = '000000';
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
    if (options.method == 'GET' && options.uri.path.endsWith('/parameters')) {
      return ResponseBody.fromString(
        jsonEncode({'code': readCode, 'data': tagData}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (!options.uri.path.endsWith('/preview')) {
      return ResponseBody.fromString(
        jsonEncode({'code': saveCode, 'data': saveData}),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return type == 'audio/wav'
        ? ResponseBody.fromBytes(
            pcm16Wav(Uint8List(3200)),
            status,
            headers: {
              Headers.contentTypeHeader: [type],
            },
          )
        : ResponseBody.fromString(
            jsonEncode({'code': code, 'message': 'DO NOT EXPOSE RAW MESSAGE'}),
            status,
            headers: {
              Headers.contentTypeHeader: [type],
            },
          );
  }
}

Map<String, Object?> wireConfig({int? version}) => {
  'modelId': testModelId,
  'editable': true,
  'parameters': params(),
  'defaults': params(.95),
  'rowVersion': version,
};
void main() {
  late DramaWire wire;
  late AccountApi api;
  late ApiDramaVoiceSettings repo;
  setUp(() {
    wire = DramaWire();
    api = AccountApi(
      AppConfig.parse(
        environment: 'dev',
        apiBaseUrl: 'https://agent.invalid/aiassistant-api/',
        sdkApiBaseUrl: 'https://sdk.invalid/aiassistant-sdk-api/',
      ),
      wire,
      client: Dio()..httpClientAdapter = wire,
      signing: C1Transport(wire),
    );
    repo = ApiDramaVoiceSettings(api);
  });
  tearDown(() => api.close());
  test(
    'voice sheet previews the latest saved parameters on the current clone',
    () async {
      final models = _ProfessionalCatalog();
      final scope = ProviderContainer(
        overrides: [
          loginEpochProvider.overrideWithValue(1),
          accountApiProvider.overrideWithValue(api),
          callModelRepositoryProvider.overrideWithValue(models),
        ],
      );
      addTearDown(scope.dispose);
      scope.listen(callModelControllerProvider, (_, _) {});
      final controller = scope.read(callModelControllerProvider.notifier);
      await controller.load();
      final preview = scope.read(cloneVoicePreviewLoaderProvider);
      for (final speed in [.9, 1.2]) {
        wire.tagData = {...wireConfig(version: 1), 'parameters': params(speed)};
        expect(await preview(testModelId, current: true), hasLength(3244));
        expect(
          wire.requests[wire.requests.length - 2].uri.path,
          endsWith('/professional/parameters'),
        );
        expect(
          wire.requests.last.uri.path,
          endsWith('/professional/parameters/preview'),
        );
        final body = jsonDecode(utf8.decode(wire.bodies.last)) as Map;
        expect(body['modelId'], testModelId);
        expect(body['parameters'], params(speed));
      }
      await preview(testModelId);
      expect(wire.requests.last.uri.path, endsWith('/candidate/preview'));
      wire.tagData = {...wireConfig(version: 1), 'editable': false};
      await preview(testModelId, current: true);
      expect(wire.requests.last.uri.path, endsWith('/clone/preview'));
      wire.readCode = 'AC0003';
      await preview(testModelId, current: true);
      expect(wire.requests.last.uri.path, endsWith('/clone/preview'));
      models.enabled = false;
      await controller.load();
      final calls = wire.requests.length;
      await preview(testModelId, current: true);
      expect(wire.requests, hasLength(calls + 1));
      expect(wire.requests.last.uri.path, endsWith('/clone/preview'));
    },
  );

  test('read targets the public call model and preserves defaults', () async {
    wire.tagData = wireConfig();
    final result = await repo.load(testModelId);
    expect(result.defaults.parameters['speed'], .95);
    expect(wire.requests.single.uri.path, endsWith('/professional/parameters'));
    expect(wire.requests.single.uri.queryParameters, {'modelId': testModelId});
    expect(wire.requests.single.method, 'GET');
  });
  for (final bad in ['identity', 'missing', 'range', 'defaults']) {
    test('reject invalid model configuration: $bad', () async {
      final item = wireConfig();
      switch (bad) {
        case 'identity':
          item['modelId'] = 'other';
        case 'missing':
          (item['parameters'] as Map).remove('volume');
        case 'range':
          (item['parameters'] as Map)['speed'] = 3;
        case 'defaults':
          item.remove('defaults');
      }
      wire.tagData = item;
      await expectLater(repo.load(testModelId), throwsA(anything));
    });
  }
  test('POST WAV preview signs exact full path/body without saving', () async {
    final t = configuration();
    final draft = t.value.change('speed', 1.15);
    final audio = await repo.preview(t, draft, '你好');
    expect(audio.length, 3244);
    final request = wire.requests.single;
    final body = jsonDecode(utf8.decode(wire.bodies.single)) as Map;
    expect(
      request.uri.path,
      '/aiassistant-sdk-api/api/account/settings/voice-clone/professional/parameters/preview',
    );
    expect(request.method, 'POST');
    expect(request.headers['Accept'], 'audio/wav, application/json');
    expect(body['parameters'], draft.parameters);
    expect(body.containsKey('direction'), false);
    expect(body.containsKey('userId'), false);
    expect(body.containsKey('voiceId'), false);
    final h = request.headers;
    final signature = C1RequestSigner.sign(
      method: 'POST',
      uri: request.uri,
      requestId: h['X-Reqid'] as String,
      timestamp: int.parse(h['X-Timestamp'] as String),
      deviceId: h['X-Udid'] as String,
      apiKey: h['X-Api-Key'] as String,
      secret: 'test-secret',
      clientContext: h['X-Client-Context'] as String,
      accessToken: 'synthetic-token',
      body: wire.bodies.single,
    );
    expect(h['X-Sign'], signature);
    expect(wire.requests.length, 1);
  });
  test('save signs exact PUT with model and optimistic version', () async {
    final config = configuration(version: 2);
    wire.saveData = wireConfig(version: 3);
    final result = await repo.save(config, config.value);
    expect(result.rowVersion, 3);
    final body = jsonDecode(utf8.decode(wire.bodies.single)) as Map;
    expect(body.keys.toSet(), {'modelId', 'parameters', 'rowVersion'});
    expect(body['modelId'], testModelId);
    expect(body['rowVersion'], 2);
    final r = wire.requests.single, h = r.headers;
    expect(r.method, 'PUT');
    expect(r.uri.path, endsWith('/professional/parameters'));
    expect(
      h['X-Sign'],
      C1RequestSigner.sign(
        method: 'PUT',
        uri: r.uri,
        requestId: h['X-Reqid'] as String,
        timestamp: int.parse(h['X-Timestamp'] as String),
        deviceId: h['X-Udid'] as String,
        apiKey: h['X-Api-Key'] as String,
        secret: 'test-secret',
        clientContext: h['X-Client-Context'] as String,
        accessToken: 'synthetic-token',
        body: wire.bodies.last,
      ),
    );
  });
  test('HTTP 200 business error or wrong model remains a failure', () async {
    wire.saveCode = 'AC0005';
    final config = configuration();
    await expectLater(
      repo.save(config, config.value),
      throwsA(isA<ApiCodeFailure>()),
    );
    wire.saveCode = '000000';
    wire.saveData = {...wireConfig(), 'modelId': 'other'};
    await expectLater(repo.save(config, config.value), throwsFormatException);
    expect(wire.requests.length, 2);
  });
  test('HTTP200 JSON business error cannot become audio', () async {
    wire.type = 'application/json';
    await expectLater(
      repo.preview(configuration(), configuration().value, 'text'),
      throwsA(isA<ApiCodeFailure>().having((e) => e.code, 'code', 'AC0005')),
    );
  });
  test('wrong media type and invalid path stay rejected', () async {
    wire.type = 'text/html';
    await expectLater(
      repo.preview(configuration(), configuration().value, 'text'),
      throwsA(anything),
    );
    final count = wire.requests.length;
    await expectLater(
      api.previewDramaTag('../other', '{}', cancellation: CancelToken()),
      throwsA(anything),
    );
    expect(wire.requests.length, count);
  });
}
