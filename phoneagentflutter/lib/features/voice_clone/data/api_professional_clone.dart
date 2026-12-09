import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../core/network/account_api.dart';
import '../../../core/network/account_session.dart';
import '../domain/chat_clone_ports.dart';
import '../domain/chat_clone_session.dart';
import '../domain/clone_candidate.dart';
import 'api_chat_clone_generation.dart';
import 'clone_candidate_mapper.dart';
import 'voiceprint_reference_wav.dart';

enum ProfessionalCloneStatus {
  certificationRequired,
  pendingPayment,
  recording,
  training,
  failed,
  ready,
}

class ProfessionalCloneQuote {
  const ProfessionalCloneQuote(
    this.id,
    this.quickPoints,
    this.trainingPoints,
    this.totalPoints,
    this.requiresCertification, {
    this.revision = 0,
  });

  final String id;
  final int quickPoints, trainingPoints, totalPoints, revision;
  final bool requiresCertification;
}

typedef ProfessionalClonePurchaseReceipt = ({
  String transactionId,
  int chargedPoints,
  int remainingPoints,
});

class ProfessionalCloneTraining {
  const ProfessionalCloneTraining(
    this.id,
    this.status,
    this.bankId,
    this.version, {
    this.providerResultUnknown = false,
    this.replacementRequired = false,
    this.certifiedAttemptId,
    this.certificationBindingId,
    this.activeBatchNo,
    this.userMessage,
    this.referenceDigest,
    this.voiceId,
  });

  final String id, bankId, version;
  final ProfessionalCloneStatus status;
  final bool providerResultUnknown;
  final bool replacementRequired;
  final String? certifiedAttemptId;
  final String? certificationBindingId;
  final String? activeBatchNo;
  final String? userMessage;
  final String? referenceDigest;
  final String? voiceId;

  String? get comparisonBindingId =>
      certificationBindingId ?? certifiedAttemptId;

  String submissionOperationId(String operationId) =>
      certificationBindingId == null
      ? operationId
      : sha256
            .convert(utf8.encode('$certificationBindingId/$operationId'))
            .toString();

  bool matchesSubmission(String operationId) =>
      activeBatchNo ==
      sha256
          .convert(utf8.encode('$id/${submissionOperationId(operationId)}'))
          .toString();

  bool acceptsDraft(ChatCloneDraft draft) =>
      draft.bank.id == bankId && draft.bank.version == version;

  bool acceptsClip(ChatCloneClip clip) =>
      comparisonBindingId != null &&
      clip.comparisonAttemptId == comparisonBindingId &&
      (clip.comparisonProof?.isNotEmpty ?? false);

  bool matchesRecording(CertifiedCloneRecording recording) =>
      referenceDigest == recording.audioSha256;
}

class ProfessionalCloneAvailability {
  const ProfessionalCloneAvailability(
    this.quickEnabled,
    this.professionalEnabled,
    this.quickPoints,
    this.trainingPoints,
  );
  final bool quickEnabled, professionalEnabled;
  final int? quickPoints, trainingPoints;
}

class ApiProfessionalClone {
  const ApiProfessionalClone(this.api);
  final AccountApi api;
  static const basePath = 'api/account/settings/voice-clone/professional';
  static const path = '$basePath/v2';

  Future<ProfessionalCloneAvailability> availability(String modelId) async {
    final data = AccountApi.object(
      await api.request('$basePath/availability', query: {'modelId': modelId}),
    );
    final quick = data['quickEnabled'];
    final professional = data['professionalEnabled'];
    final quickPoints = data['quickPoints'];
    final trainingPoints = data['professionalPoints'];
    if (quick is! bool ||
        professional is! bool ||
        quickPoints != null && (quickPoints is! int || quickPoints < 0) ||
        trainingPoints != null &&
            (trainingPoints is! int || trainingPoints < 0)) {
      throw ApiFailure.invalidResponse;
    }
    return ProfessionalCloneAvailability(
      quick,
      professional,
      quickPoints as int?,
      trainingPoints as int?,
    );
  }

  Future<ProfessionalCloneTraining> enroll(
    String modelId, {
    String? replacesTrainingId,
  }) async => _training(
    await api.request(
      '$path/enrollment',
      method: 'POST',
      body: {
        'modelId': modelId,
        if (replacesTrainingId != null)
          'replacesTrainingId': replacesTrainingId,
      },
    ),
    modelId,
  );

  Future<ProfessionalCloneQuote> quote(
    String modelId,
    CertifiedCloneRecording recording, {
    String? enrollmentId,
    String? replacesTrainingId,
  }) async => _quote(
    await api.request(
      '$path/quote',
      method: 'POST',
      body: {
        'modelId': modelId,
        'referenceDigest': recording.audioSha256,
        if (enrollmentId != null) 'enrollmentId': enrollmentId,
        if (replacesTrainingId != null)
          'replacesTrainingId': replacesTrainingId,
      },
      exposedCodes: const {'AC0001', 'AC0003', 'AC0005', 'AC9999', 'PV0002'},
    ),
  );

  static ProfessionalCloneQuote _quote(Object? value) {
    final data = AccountApi.object(value);
    final quick = data['quickPoints'];
    final training = data['professionalPoints'];
    final total = data['totalPoints'];
    final certification = data['requiresCertification'];
    final revision = data['quoteRevision'];
    if (quick is! int ||
        training is! int ||
        total is! int ||
        quick < 0 ||
        training < 0 ||
        certification is! bool ||
        revision is! int ||
        revision < 0 ||
        total != training + quick) {
      throw ApiFailure.invalidResponse;
    }
    return ProfessionalCloneQuote(
      _id(data['quoteId']),
      quick,
      training,
      total,
      certification,
      revision: revision,
    );
  }

  Future<
    ({
      ProfessionalCloneTraining training,
      ProfessionalClonePurchaseReceipt? receipt,
    })
  >
  purchase(
    String modelId,
    ProfessionalCloneQuote quote,
    String operationId,
  ) async {
    final data = AccountApi.object(
      await api.request(
        '$path/purchase',
        method: 'POST',
        body: {
          'quoteId': quote.id,
          'operationId': operationId,
          'quoteRevision': quote.revision,
        },
        exposedCodes: const {
          'AC0001',
          'AC0003',
          'AC0005',
          'PV0001',
          'PV0002',
          'PV0003',
        },
      ),
    );
    return (
      training: _training(data, modelId),
      receipt: _purchaseReceipt(data['purchaseReceipt'], quote.id, operationId),
    );
  }

  Future<
    ({
      ProfessionalCloneTraining training,
      ProfessionalClonePurchaseReceipt? receipt,
    })?
  >
  purchaseResult(
    String modelId,
    ProfessionalCloneQuote quote,
    String operationId,
  ) async {
    final result = await api.request(
      '$path/purchase/result',
      query: {'quoteId': quote.id, 'operationId': operationId},
      exposedCodes: const {'PV0003', 'AC0001'},
    );
    if (result == null) return null;
    final data = AccountApi.object(result);
    return (
      training: _training(data, modelId, id: quote.id),
      receipt: _purchaseReceipt(data['purchaseReceipt'], quote.id, operationId),
    );
  }

  ProfessionalClonePurchaseReceipt? _purchaseReceipt(
    Object? value,
    String quoteId,
    String operationId,
  ) {
    if (value is! Map<String, dynamic> ||
        value['quoteId'] != quoteId ||
        value['operationId'] != operationId) {
      return null;
    }
    final transactionId = value['transactionId'];
    final charged = value['chargedPoints'];
    final remaining = value['remainingPoints'];
    if (transactionId is! String ||
        transactionId.isEmpty ||
        charged is! int ||
        charged <= 0 ||
        remaining is! int ||
        remaining < 0) {
      return null;
    }
    return (
      transactionId: transactionId,
      chargedPoints: charged,
      remainingPoints: remaining,
    );
  }

  Future<ProfessionalCloneTraining?> current(
    String modelId, {
    CertifiedCloneRecording? recording,
  }) async {
    final result = await api.request(
      '$path/trainings/current',
      method: recording == null ? 'GET' : 'POST',
      query: recording == null ? {'modelId': modelId} : null,
      body: recording == null
          ? null
          : {'modelId': modelId, 'referenceDigest': recording.audioSha256},
    );
    return result == null ? null : _training(result, modelId);
  }

  Future<ProfessionalCloneTraining> read(String modelId, String id) async =>
      _training(
        await api.request('$path/trainings/${_id(id)}'),
        modelId,
        id: id,
      );

  Future<ProfessionalCloneTraining> certify(
    String modelId,
    String trainingId,
    String attemptId,
  ) async => _training(
    await api.request(
      '$path/trainings/${_id(trainingId)}/certify',
      method: 'POST',
      body: {'attemptId': attemptId},
    ),
    modelId,
    id: trainingId,
  );

  Future<ProfessionalCloneTraining?> bindReference(
    String modelId,
    String trainingId,
    CertifiedCloneRecording recording, {
    String? expectedBindingId,
  }) async {
    final training = _training(
      await api.request(
        '$path/trainings/${_id(trainingId)}/reference',
        method: 'POST',
        body: {
          'referenceDigest': recording.audioSha256,
          if (expectedBindingId != null) 'expectedBindingId': expectedBindingId,
        },
      ),
      modelId,
      id: trainingId,
    );
    if (!training.matchesRecording(recording)) throw ApiFailure.invalidResponse;
    return training;
  }

  Future<CloneRecordingGrant> requestRecordingGrant(
    String trainingId,
    String attemptId,
  ) async => CloneCandidateMapper.recording(
    await api.request(
      '$path/trainings/${_id(trainingId)}/certified-recording-grant',
      method: 'POST',
      body: {'attemptId': attemptId},
    ),
    attemptId,
  );

  Future<String?> compareVoiceprint(
    ProfessionalCloneTraining training,
    CertifiedCloneRecording recording,
    ChatCloneClip clip,
    Uint8List answer,
  ) async {
    final data = AccountApi.object(
      await api.request(
        '$path/trainings/${_id(training.id)}/voiceprint-comparison',
        method: 'POST',
        body: {
          'questionId': clip.questionId,
          if (training.comparisonBindingId case final binding?)
            'expectedBindingId': binding,
          'referenceBase64': base64Encode(recording.audio),
          'comparisonReferenceBase64': base64Encode(
            voiceprintReferenceWav(recording.audio),
          ),
          'answerBase64': base64Encode(answer),
        },
      ),
    );
    return switch (data['status']) {
      'PASSED' => _id(data['proof']),
      'REJECTED' => null,
      'INVALID_ANSWER' => throw const ChatCloneInvalidAnswer(),
      _ => throw const ChatCloneFailure('声纹比对暂不可用，请重试'),
    };
  }

  Future<ProfessionalCloneTraining> submit(
    ProfessionalCloneTraining training,
    String operationId,
    ChatCloneSubmission submission,
    Future<Uint8List> Function(ChatCloneClip) readClip,
  ) async {
    if (submission.bank.id != training.bankId ||
        submission.bank.version != training.version ||
        submission.clips.length != 8) {
      throw const ChatCloneFailure('录音或题库版本不完整，请重新进入');
    }
    var size = 0;
    final samples = <Map<String, Object>>[];
    for (final clip in submission.clips) {
      if (!clip.validProfessional) {
        throw const ChatCloneFailure('录音不足5秒，请重新录制');
      }
      final audio = await readClip(clip);
      ApiChatCloneGeneration.validateWav(audio);
      size += audio.length;
      if (size > 5 * 1024 * 1024) {
        throw const ChatCloneFailure('录音总大小超过5MiB，请重新录制');
      }
      samples.add({
        'questionId': clip.questionId,
        'audioBase64': base64Encode(audio),
        if (clip.comparisonProof case final proof?) 'comparisonProof': proof,
      });
    }
    return _training(
      await api.request(
        '$path/trainings/${_id(training.id)}/recordings',
        method: 'POST',
        body: {
          'operationId': training.submissionOperationId(operationId),
          'questionBankId': submission.bank.id,
          'version': submission.bank.version,
          'samples': samples,
        },
      ),
      submission.modelId,
      id: training.id,
    );
  }

  ProfessionalCloneTraining _training(
    Object? response,
    String modelId, {
    String? id,
  }) {
    final data = AccountApi.object(response);
    final training = _id(data['trainingId']);
    if (data['modelId'] != modelId || (id != null && training != id)) {
      throw ApiFailure.invalidResponse;
    }
    final unknown =
        data['errorCode'] == 'PROVIDER_RESULT_UNKNOWN' ||
        data['status'] == 'PROVIDER_RESULT_UNKNOWN';
    final status = switch (data['status']) {
      'CERTIFICATION_REQUIRED' => ProfessionalCloneStatus.certificationRequired,
      'QUOTED' => ProfessionalCloneStatus.pendingPayment,
      'RECORDING' => ProfessionalCloneStatus.recording,
      'TRAINING' when !unknown => ProfessionalCloneStatus.training,
      'TRAINING' ||
      'FAILED' ||
      'PROVIDER_RESULT_UNKNOWN' => ProfessionalCloneStatus.failed,
      'READY' => ProfessionalCloneStatus.ready,
      _ => throw ApiFailure.invalidResponse,
    };
    final replacementRequired = data['replacementRequired'];
    if (replacementRequired != null && replacementRequired is! bool) {
      throw ApiFailure.invalidResponse;
    }
    final userMessage = data['userMessage'];
    return ProfessionalCloneTraining(
      training,
      status,
      _id(data['questionBankId']),
      _id(data['version']),
      replacementRequired: replacementRequired == true,
      certifiedAttemptId: data['certifiedAttemptId'] == null
          ? null
          : _id(data['certifiedAttemptId']),
      certificationBindingId: data['certificationBindingId'] == null
          ? null
          : _id(data['certificationBindingId']),
      referenceDigest: data['referenceDigest'] as String?,
      providerResultUnknown: unknown,
      userMessage:
          status == ProfessionalCloneStatus.failed &&
              !unknown &&
              userMessage is String &&
              userMessage.trim().isNotEmpty
          ? userMessage
          : null,
      activeBatchNo: data['activeBatchNo'] == null
          ? null
          : _id(data['activeBatchNo']),
      voiceId: status == ProfessionalCloneStatus.ready
          ? _id(data['voiceId'])
          : null,
    );
  }

  static String _id(Object? value) {
    if (value is! String ||
        !RegExp(r'^[A-Za-z0-9._-]{1,100}$').hasMatch(value)) {
      throw ApiFailure.invalidResponse;
    }
    return value;
  }
}
