import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/data/api_chat_clone_questions.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';

import '../../support/synthetic_account_api.dart';

Map<String, Object?> bank() => {
  'questionBankId': 'b1',
  'version': 'v1',
  'modelId': 'model-1',
  'minDurationSeconds': 5,
  'maxDurationSeconds': 60,
  'maxTotalAudioBytes': 5242880,
  'questions': [
    {'questionId': 'q07', 'sequenceNo': 1, 'title': '饮料', 'text': '你想喝什么？'},
    {'questionId': 'q01', 'sequenceNo': 2, 'title': '指路', 'text': '从楼下怎么走？'},
  ],
};
void main() {
  late SyntheticAccountApi http;
  late ApiChatCloneQuestions api;
  setUp(() {
    http = SyntheticAccountApi();
    api = ApiChatCloneQuestions(http.api);
    http.data = bank();
  });
  tearDown(() => http.api.close());
  test(
    'GET model query preserves server question order and frozen version',
    () async {
      final value = await api.load('model-1');
      expect(value.valid, true);
      expect(value.questions.map((q) => q.id), ['q07', 'q01']);
      expect(value.questions.first.text, '你想喝什么？');
      expect(value.questions.first.title, '饮料');
      expect(value.version, 'v1');
      expect(http.requests.single.method, 'GET');
      expect(http.requests.single.uri.queryParameters, {'modelId': 'model-1'});
      expect(
        http.requests.single.uri.path,
        endsWith(ApiChatCloneQuestions.path),
      );
      expect(() => value.questions.clear(), throwsUnsupportedError);
      http.data = {...bank(), 'version': 'v2'};
      final updated = await api.load('model-1');
      expect(updated.version, 'v2');
      expect(value.version, 'v1');
    },
  );
  for (final entry in <String, Object?>{
    'modelId': 'other',
    'version': '',
    'questionBankId': '',
    'minDurationSeconds': 3,
    'maxDurationSeconds': 61,
    'maxTotalAudioBytes': 5242881,
    'questions': [],
  }.entries) {
    test('reject mismatched or missing contract ${entry.key}', () async {
      http.data = {...bank(), entry.key: entry.value};
      await expectLater(api.load('model-1'), throwsA(isA<ChatCloneFailure>()));
      expect(http.requests.length, 1);
    });
  }
  for (final fault in [
    'duplicate',
    'order',
    'text',
    'title',
    'null',
    'oversize',
  ]) {
    test('reject whole malformed list without filtering: $fault', () async {
      final data = bank();
      final rows = List<Object?>.from(data['questions'] as List);
      data['questions'] = rows;
      switch (fault) {
        case 'duplicate':
          (rows[1] as Map)['questionId'] = 'q07';
        case 'order':
          rows.setAll(0, rows.reversed.toList());
        case 'text':
          (rows[0] as Map)['text'] = '  ';
        case 'title':
          (rows[0] as Map)['title'] = '';
        case 'null':
          rows[0] = null;
        case 'oversize':
          data['questions'] = List.generate(
            21,
            (i) => {
              'questionId': 'q$i',
              'sequenceNo': i + 1,
              'title': '题$i',
              'text': '问题$i',
            },
          );
      }
      http.data = data;
      await expectLater(api.load('model-1'), throwsA(anything));
    });
  }
  test('invalid requested model never sends a request', () async {
    await expectLater(api.load('../other'), throwsA(isA<ChatCloneFailure>()));
    expect(http.requests, isEmpty);
  });
  test(
    'HTTP and business failure stay failures without fallback question',
    () async {
      http.status = 503;
      await expectLater(api.load('model-1'), throwsA(anything));
      http.status = 200;
      http.code = 'AC0003';
      await expectLater(api.load('model-1'), throwsA(anything));
    },
  );
}
