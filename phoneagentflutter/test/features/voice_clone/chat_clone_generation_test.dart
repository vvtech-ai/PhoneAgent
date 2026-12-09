import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/data/api_chat_clone_generation.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_model.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';

import '../../support/synthetic_account_api.dart';

void main() {
  late SyntheticAccountApi http;
  late ApiChatCloneGeneration generation;
  late ChatCloneSubmission submission;
  var reads = 0;
  setUp(() {
    reads = 0;
    http = SyntheticAccountApi();
    generation = ApiChatCloneGeneration(
      http.api,
      newBatchNo: () => 'stable-batch',
      readClip: (clip) async {
        reads++;
        return pcm16Wav(Uint8List(clip.durationMs * 32));
      },
    );
    submission = ChatCloneSubmission(
      modelId: '202610210000000321',
      bank: ChatCloneQuestionBank(
        id: 'bank',
        version: 'v1',
        questions: const [ChatCloneQuestion(id: 'q1', text: '这是问题，不是回答')],
      ),
      clips: const [
        ChatCloneClip(questionId: 'q1', path: 'local', durationMs: 5000),
      ],
    );
    http.data = {
      'batchNo': 'stable-batch',
      'modelId': submission.modelId,
      'status': 'READY',
      'voiceId': 'voice',
      'sampleCount': 1,
    };
  });
  tearDown(() => http.api.close());
  test('ordered JSON WAV upload uses SDK path and never sends question as reference', () async {
    expect(
      await generation.generate(submission),
      ChatCloneGenerationResult.succeeded,
    );
    final request = http.requests.single;
    expect(request.path, endsWith(ApiChatCloneGeneration.path));
    expect(request.method, 'POST');
    expect(request.receiveTimeout, const Duration(minutes: 5));
    final body = jsonDecode(request.data as String) as Map;
    expect(body['batchNo'], 'stable-batch');
    expect(body.containsKey('accountId'), false);
    final sample = (body['samples'] as List).single as Map;
    expect(sample.containsKey('referenceText'), false);
    expect(base64Decode(sample['audioBase64'] as String).length, 160044);
    expect(http.requests.length, 1); // No extra activation or preview download.
  });
  test('processing retry preserves exact body and batch without rereading changed files', () async {
    http.data = {...http.data as Map, 'status': 'PROCESSING'};
    expect(
      await generation.generate(submission),
      ChatCloneGenerationResult.processing,
    );
    final original = http.requests.single.data;
    http.data = {...http.data as Map, 'status': 'READY'};
    await generation.generate(submission);
    expect(http.requests.last.data, original);
    expect(reads, 1);
  });
  test('reject replacement submission after body frozen', () async {
    await generation.generate(submission);
    final other = ChatCloneSubmission(
      modelId: submission.modelId,
      bank: submission.bank,
      clips: submission.clips,
    );
    await expectLater(
      generation.generate(other),
      throwsA(isA<ChatCloneFailure>()),
    );
    expect(http.requests.length, 1);
  });
  test(
    'FAILED and HTTP200 business rejection never report success or raw message',
    () async {
      http.data = {
        ...http.data as Map,
        'status': 'FAILED',
        'errorCode': 'CLONE_FAILED',
      };
      await expectLater(
        generation.generate(submission),
        throwsA(isA<ChatCloneFailure>()),
      );
      http.code = 'AC0005';
      await expectLater(
        generation.generate(submission),
        throwsA(isA<ChatCloneFailure>()),
      );
    },
  );
  test('reject malformed READY and model mismatch', () async {
    http.data = {...http.data as Map, 'voiceId': ''};
    await expectLater(generation.generate(submission), throwsA(anything));
    http.data = {...http.data as Map, 'modelId': 'other', 'voiceId': 'voice'};
    await expectLater(generation.generate(submission), throwsA(anything));
  });
  test(
    'reject wrong duration, WAV shape and total >5MiB before HTTP',
    () async {
      expect(
        () =>
            ApiChatCloneGeneration.validateWav(pcm16Wav(Uint8List(4999 * 32))),
        throwsA(isA<ChatCloneFailure>()),
      );
      final clips = List.generate(
        3,
        (i) => ChatCloneClip(questionId: '$i', path: '$i', durationMs: 60000),
      );
      final large = ChatCloneSubmission(
        modelId: 'm',
        bank: ChatCloneQuestionBank(
          id: 'b',
          version: 'v',
          questions: List.generate(
            3,
            (i) => ChatCloneQuestion(id: '$i', text: 'Q'),
          ),
        ),
        clips: clips,
      );
      await expectLater(
        generation.generate(large),
        throwsA(isA<ChatCloneFailure>()),
      );
      expect(http.requests, isEmpty);
    },
  );
  test('model ID routing keeps capability guards without provider or environment gating', () {
    CallModel model(
      String id,
      String provider,
      String name, {
      bool available = true,
      bool? supportsClone,
    }) => CallModel(
      id: id,
      provider: provider,
      name: name,
      description: '',
      available: available,
      active: true,
      supportsVoiceClone: supportsClone,
    );
    expect(isChatCloneModel(model('x', '', 'FishAudioDrama3')), false);
    expect(isChatCloneModel(model('x', 'FishAudioDrama3', 'other')), false);
    expect(isChatCloneModel(model('x', ' fishaudiodrama3 ', 'other')), false);
    expect(isChatCloneModel(model('202610210000000321', '', 'x')), true);
    expect(
      isChatCloneModel(
        model('202610210000000321', 'FIRERED_S2S', 'FishAudioDrama3'),
      ),
      true,
    );
    expect(
      isChatCloneModel(model('202610210000000321', '', 'x', available: false)),
      false,
    );
    expect(
      isChatCloneModel(
        model('202610210000000321', '', 'x', supportsClone: false),
      ),
      false,
    );
    expect(
      isChatCloneModel(
        model('x', 'FishAudioDrama3', 'other', supportsClone: false),
      ),
      false,
    );
    expect(
      isChatCloneModel(
        model(
          '202611040000000301',
          'CLONE_FIRERED_DRAMA',
          'FireRed Drama 3 声音克隆',
        ),
      ),
      false,
    );
  });
}
