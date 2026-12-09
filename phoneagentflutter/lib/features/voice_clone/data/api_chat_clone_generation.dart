import 'dart:convert';
import 'dart:typed_data';

import '../../../core/network/account_api.dart';
import '../../../core/network/account_session.dart';
import '../../../core/network/signing/c1_transport.dart';
import '../domain/chat_clone_session.dart';

/// Single-upload Drama3 contract. One instance belongs to one recording flow.
/// The encoded body is frozen before sending, including for unknown-result retry.
class ApiChatCloneGeneration {
  ApiChatCloneGeneration(
    this.api, {
    required this.readClip,
    String Function()? newBatchNo,
  }) : _newBatchNo = newBatchNo ?? C1Transport.newDeviceId;
  final AccountApi api;
  final Future<Uint8List> Function(ChatCloneClip) readClip;
  final String Function() _newBatchNo;
  String? _body;
  ChatCloneSubmission? _submission;
  static const path = 'api/account/settings/voice-clone/drama-demo/batches';
  static const codes = {
    'AC0001',
    'AC0002',
    'AC0003',
    'AC0005',
    'AC0008',
    'AC0009',
    'AC9999',
  };

  Future<ChatCloneGenerationResult> generate(
    ChatCloneSubmission submission,
  ) async {
    if (_submission != null && !identical(_submission, submission)) {
      throw const ChatCloneFailure('录音内容已变化，请重新开始');
    }
    if (_body == null) {
      if (!submission.bank.valid ||
          submission.clips.isEmpty ||
          submission.clips.length > 20 ||
          submission.clips.length != submission.bank.questions.length ||
          submission.modelId.isEmpty) {
        throw const ChatCloneFailure('录音数量或题库不符合要求');
      }
      var total = 0;
      final samples = <Map<String, String>>[];
      for (var i = 0; i < submission.clips.length; i++) {
        final clip = submission.clips[i];
        if (!clip.valid || clip.questionId != submission.bank.questions[i].id) {
          throw const ChatCloneFailure('录音不完整或顺序错误，请重新录制');
        }
        final bytes = await readClip(clip);
        validateWav(bytes);
        total += bytes.length;
        if (total > 5 * 1024 * 1024) {
          throw const ChatCloneFailure('录音总大小超过5MiB，请重新录制');
        }
        // Answers are not transcribed here. Never send question text as reference.
        samples.add({'audioBase64': base64Encode(bytes)});
      }
      final batch = _newBatchNo();
      if (!RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(batch)) {
        throw StateError('Invalid batch identity');
      }
      _body = jsonEncode({
        'batchNo': batch,
        'modelId': submission.modelId,
        'displayName': '我的克隆音色',
        'samples': samples,
      });
      _submission = submission;
    }
    try {
      final data = AccountApi.object(
        await api.request(
          path,
          method: 'POST',
          body: _body,
          exposedCodes: codes,
          exposedStatuses: const {400, 403, 413},
        ),
      );
      if (data['modelId'] != submission.modelId ||
          data['batchNo'] != jsonDecode(_body!)['batchNo']) {
        throw ApiFailure.invalidResponse;
      }
      switch (data['status']) {
        case 'READY':
          if (data['voiceId'] is! String ||
              (data['voiceId'] as String).isEmpty ||
              data['sampleCount'] != submission.clips.length) {
            throw ApiFailure.invalidResponse;
          }
          return ChatCloneGenerationResult.succeeded;
        case 'PROCESSING':
          return ChatCloneGenerationResult.processing;
        case 'FAILED':
          throw ChatCloneFailure(_stage(data['errorCode']));
        default:
          throw ApiFailure.invalidResponse;
      }
    } on ApiCodeFailure catch (e) {
      throw ChatCloneFailure(switch (e.code) {
        'AC0001' => '录音参数不符合要求，请检查时长、格式和大小',
        'AC0002' => '登录已失效，请重新登录',
        'AC0003' => '当前账号或模型无权进行声音克隆',
        'AC0005' => '本批录音或默认音色存在冲突，请刷新后重新确认',
        'AC0008' => '请求校验失败，请重试原批次',
        'AC0009' => '请求签名校验失败，请检查当前环境配置',
        _ => '音色生成失败，可重试原批次，请勿重复新建',
      });
    } on ApiHttpFailure catch (e) {
      throw ChatCloneFailure(
        e.statusCode == 413 ? '录音请求过大，请重新录制' : '录音请求被拒绝，请检查参数或权限',
      );
    }
  }

  static String _stage(Object? code) => switch (code) {
    'RECORDING_ARCHIVE_FAILED' => '录音保存失败，可重试原批次',
    'CLONE_FAILED' => '音色生成失败，可重试原批次',
    'PREVIEW_FAILED' => '试听生成失败，可重试原批次',
    'DEFAULT_REPLACEMENT_FAILED' => '默认音色更新失败，请刷新后重新确认',
    _ => '音色生成失败，可重试原批次',
  };

  /// Our private recorder emits canonical PCM16 WAV; reject changed/corrupt files.
  static void validateWav(Uint8List bytes) {
    bool text(int offset, String value) =>
        ascii.decode(
          bytes.sublist(offset, offset + value.length),
          allowInvalid: true,
        ) ==
        value;
    if (bytes.length < 44 ||
        !text(0, 'RIFF') ||
        !text(8, 'WAVE') ||
        !text(12, 'fmt ') ||
        !text(36, 'data')) {
      throw const ChatCloneFailure('录音文件格式无效，请重新录制');
    }
    final d = ByteData.sublistView(bytes);
    final rate = d.getUint32(24, Endian.little);
    final channels = d.getUint16(22, Endian.little);
    final length = d.getUint32(40, Endian.little);
    if (d.getUint16(20, Endian.little) != 1 ||
        d.getUint16(34, Endian.little) != 16 ||
        rate < 16000 ||
        rate > 48000 ||
        channels < 1 ||
        channels > 2 ||
        d.getUint32(4, Endian.little) != bytes.length - 8 ||
        d.getUint32(16, Endian.little) != 16 ||
        d.getUint16(32, Endian.little) != channels * 2 ||
        d.getUint32(28, Endian.little) != rate * channels * 2 ||
        length != bytes.length - 44 ||
        length % (channels * 2) != 0 ||
        length < rate * channels * 2 * 5 ||
        length > rate * channels * 2 * 60) {
      throw const ChatCloneFailure('每段录音须为5～60秒的PCM16 WAV');
    }
  }
}
