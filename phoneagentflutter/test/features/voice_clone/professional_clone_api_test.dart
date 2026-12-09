import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/features/voice_clone/data/api_professional_clone.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';

import '../../support/synthetic_account_api.dart';

Map<String, Object> training(String status) => {
  'trainingId': 'training-1',
  'modelId': 'arbitrary-model',
  'status': status,
  if (status == 'READY') 'voiceId': 'voice-1',
  'questionBankId': 'bank-1',
  'version': 'rev-1',
};

void main() {
  test(
    'status preserves the original user message only on definite failure',
    () async {
      final wire = SyntheticAccountApi();
      final client = ApiProfessionalClone(wire.api);
      const detail = '请提供 5–60 秒的录音，建议 5–20 秒连续清晰朗读';
      wire.data = {...training('FAILED'), 'userMessage': detail};
      expect(
        (await client.read('arbitrary-model', 'training-1')).userMessage,
        detail,
      );

      for (final payload in [
        training('FAILED'),
        {...training('FAILED'), 'userMessage': ' '},
        {
          ...training('FAILED'),
          'userMessage': ['invalid'],
        },
        {...training('READY'), 'userMessage': detail},
        {
          ...training('FAILED'),
          'errorCode': 'PROVIDER_RESULT_UNKNOWN',
          'userMessage': detail,
        },
      ]) {
        wire.data = payload;
        expect(
          (await client.read('arbitrary-model', 'training-1')).userMessage,
          isNull,
        );
      }
    },
  );

  test(
    'professional quote and purchase share server identity and exact totals',
    () async {
      final wire = SyntheticAccountApi();
      final client = ApiProfessionalClone(wire.api);
      wire.beforeResponse = (request) async {
        wire.data = switch (request.uri.path.split('/').last) {
          'quote' => {
            'quoteId': 'quote-1',
            'quickPoints': 300,
            'professionalPoints': 700,
            'totalPoints': 1000,
            'requiresCertification': false,
            'quoteRevision': 3,
          },
          'purchase' => training('RECORDING'),
          _ => throw StateError('Unexpected request'),
        };
      };
      final local = CertifiedCloneRecording(
        audio: Uint8List(4),
        audioSha256: 'a' * 64,
        personFingerprint: 'fixture',
        scriptVersion: 'v1',
        receipt: 'not-sent',
      );
      final quote = await client.quote('arbitrary-model', local);
      expect(quote.totalPoints, 1000);
      final result = await client.purchase(
        'arbitrary-model',
        quote,
        'same-operation',
      );
      expect(result.training.status, ProfessionalCloneStatus.recording);
      expect(result.receipt, isNull);
      expect(wire.requests.first.data, {
        'modelId': 'arbitrary-model',
        'referenceDigest': 'a' * 64,
      });
      expect(wire.requests.last.data, {
        'quoteId': 'quote-1',
        'operationId': 'same-operation',
        'quoteRevision': 3,
      });
    },
  );

  test(
    'purchase accepts only a positive debit receipt for the same transaction',
    () async {
      final wire = SyntheticAccountApi();
      final client = ApiProfessionalClone(wire.api);
      const quote = ProfessionalCloneQuote('quote-1', 300, 0, 300, true);
      final receipt = <String, Object>{
        'quoteId': 'quote-1',
        'operationId': 'pay-1',
        'transactionId': '101',
        'chargedPoints': 275,
        'remainingPoints': 0,
      };
      wire.data = {
        ...training('CERTIFICATION_REQUIRED'),
        'purchaseReceipt': receipt,
      };
      final result = await client.purchase('arbitrary-model', quote, 'pay-1');
      expect(result.receipt, (
        transactionId: '101',
        chargedPoints: 275,
        remainingPoints: 0,
      ));
      for (final badField in [
        const MapEntry('quoteId', 'other-quote'),
        const MapEntry('operationId', 'other-operation'),
        const MapEntry('transactionId', ''),
        const MapEntry('chargedPoints', 0),
        const MapEntry('remainingPoints', -1),
      ]) {
        wire.data = {
          ...training('CERTIFICATION_REQUIRED'),
          'purchaseReceipt': {...receipt, badField.key: badField.value},
        };
        final invalid = await client.purchase(
          'arbitrary-model',
          quote,
          'pay-1',
        );
        expect(
          invalid.training.status,
          ProfessionalCloneStatus.certificationRequired,
        );
        expect(invalid.receipt, isNull);
      }
    },
  );

  test(
    'comparison sends the local reference and current answer separately',
    () async {
      final wire = SyntheticAccountApi();
      wire.data = {'status': 'PASSED', 'proof': 'proof-1'};
      final client = ApiProfessionalClone(wire.api);
      const run = ProfessionalCloneTraining(
        'training-1',
        ProfessionalCloneStatus.recording,
        'bank-1',
        'rev-1',
        certifiedAttemptId: 'attempt-1',
        certificationBindingId: 'binding-2',
      );
      final original = pcm16Wav(Uint8List(24000 * 2));
      final wav = ByteData.sublistView(original)
        ..setUint32(24, 24000, Endian.little)
        ..setUint32(28, 48000, Endian.little)
        ..setInt16(44, -300, Endian.little)
        ..setInt16(46, -21, Endian.little)
        ..setInt16(48, 40, Endian.little)
        ..setInt16(50, 230, Endian.little);
      final expected = pcm16Wav(Uint8List(16000 * 2));
      ByteData.sublistView(expected)
        ..setInt16(44, wav.getInt16(44, Endian.little), Endian.little)
        ..setInt16(46, 10, Endian.little)
        ..setInt16(48, 230, Endian.little);
      final reference = CertifiedCloneRecording(
        audio: original,
        audioSha256: 'a' * 64,
        personFingerprint: 'fingerprint',
        scriptVersion: 'version',
        receipt: 'receipt',
      );
      const clip = ChatCloneClip(
        questionId: 'question-2',
        path: 'clip.wav',
        durationMs: 5000,
      );
      final answer = Uint8List.fromList([3, 4]);
      expect(
        await client.compareVoiceprint(run, reference, clip, answer),
        'proof-1',
      );
      expect(
        wire.requests.single.uri.path,
        endsWith('/training-1/voiceprint-comparison'),
      );
      expect(wire.requests.single.data, {
        'questionId': 'question-2',
        'expectedBindingId': 'binding-2',
        'referenceBase64': base64Encode(reference.audio),
        'comparisonReferenceBase64': base64Encode(expected),
        'answerBase64': base64Encode(answer),
      });
    },
  );

  test('submit binds all question IDs and does not turn an unrelated result into success', () async {
    final wire = SyntheticAccountApi();
    final client = ApiProfessionalClone(wire.api);
    wire.data = training('TRAINING');
    final bank = ChatCloneQuestionBank(
      id: 'bank-1',
      version: 'rev-1',
      questions: List.generate(
        8,
        (i) => ChatCloneQuestion(id: 'q-$i', text: '问题 $i'),
      ),
    );
    final submission = ChatCloneSubmission(
      modelId: 'arbitrary-model',
      bank: bank,
      clips: [
        for (final question in bank.questions)
          ChatCloneClip(
            questionId: question.id,
            path: 'fixture',
            durationMs: 5500,
            comparisonProof: 'proof-${question.id}',
          ),
      ],
    );
    final result = await client.submit(
      const ProfessionalCloneTraining(
        'training-1',
        ProfessionalCloneStatus.recording,
        'bank-1',
        'rev-1',
      ),
      'same-op',
      submission,
      (_) async => pcm16Wav(Uint8List(5500 * 32)),
    );
    expect(result.status, ProfessionalCloneStatus.training);
    final request = wire.requests.single.data as Map;
    expect(request['questionBankId'], 'bank-1');
    expect(request['version'], 'rev-1');
    expect((request['samples'] as List).first['comparisonProof'], 'proof-q-0');
    expect(
      (request['samples'] as List).map((row) => row['questionId']),
      bank.questions.map((question) => question.id),
    );
    wire.data = {...training('READY'), 'modelId': 'other'};
    await expectLater(
      client.read('arbitrary-model', 'training-1'),
      throwsA(ApiFailure.invalidResponse),
    );
  });
}
