import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../domain/chat_clone_session.dart';
import 'api_chat_clone_generation.dart';

/// Owns only this feature's private account/session directory. Never follows links.
class LocalChatCloneRecordings {
  LocalChatCloneRecordings({required Directory root, required String accountId})
    : _account = Directory(
        '${root.path}/account_${base64Url.encode(utf8.encode(accountId)).replaceAll('=', '')}',
      ) {
    if (accountId.isEmpty) throw ArgumentError('Missing account');
  }
  final Directory _account;

  Future<void> saveBank(ChatCloneQuestionBank bank) async {
    final session = _session;
    if (session == null) throw const ChatCloneFailure('录音会话已变化');
    final target = File('${session.path}/bank.json');
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'id': bank.id,
        'version': bank.version,
        'questions': [
          for (final q in bank.questions)
            {'id': q.id, 'text': q.text, 'title': q.title},
        ],
      }),
      flush: true,
    );
    await temporary.rename(target.path);
  }

  Future<ChatCloneDraft?> restoreDraft() async {
    try {
      return await _readDraft();
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<ChatCloneDraft?> _readDraft() async {
    if (!await _account.exists()) return null;
    Directory? session;
    await for (final entry in _account.list(followLinks: false)) {
      if (entry is Directory &&
          RegExp(r'^session_[0-9]+_[0-9]+$')
              .hasMatch(entry.path.split('/').last)) {
        if (session != null) return null;
        session = entry;
      }
    }
    if (session == null) return null;
    final snapshot = File('${session.path}/bank.json');
    if (!await snapshot.exists()) return null;
    final data = jsonDecode(await snapshot.readAsString()) as Map;
    final bank = ChatCloneQuestionBank(
      id: data['id'] as String,
      version: data['version'] as String,
      questions: [
        for (final q in data['questions'] as List)
          ChatCloneQuestion(
            id: q['id'] as String,
            text: q['text'] as String,
            title: q['title'] as String,
          ),
      ],
    );
    if (!bank.valid || bank.questions.length != 8) {
      return null;
    }
    _session = session;
    _clips.clear();
    final manifest = File('${session.path}/manifest.json');
    if (await manifest.exists()) {
      final rows = jsonDecode(await manifest.readAsString())['clips'] as List;
      final questionIds = bank.questions.map((q) => q.id).toSet();
      for (final row in rows) {
        final clip = ChatCloneClip(
          questionId: row['questionId'] as String,
          path: '${session.path}/${row['path']}',
          byteSize: row['byteSize'] as int,
          durationMs: row['durationMs'] as int,
          effectiveVoiceMs: row['effectiveVoiceMs'] as int?,
          comparisonProof: row['comparisonProof'] as String?,
          comparisonAttemptId: row['comparisonAttemptId'] as String?,
          audioSha256: row['audioSha256'] as String?,
        );
        if (!questionIds.contains(clip.questionId) ||
            !_owns(clip) ||
            !clip.validProfessional) {
          continue;
        }
        try {
          final bytes = await readClip(clip);
          ApiChatCloneGeneration.validateWav(bytes);
          final format = ByteData.sublistView(bytes);
          if (bytes.length == clip.byteSize &&
              format.getUint32(24, Endian.little) == 16000 &&
              format.getUint16(22, Endian.little) == 1) {
            _clips[clip.questionId] = clip;
          }
        } on ChatCloneFailure {
          // A missing file returns this question to the incomplete state.
        }
      }
    }
    return ChatCloneDraft(bank, _clips.values.toList(growable: false));
  }

  Directory? _session;
  final Map<String, ChatCloneClip> _clips = {};
  int _epoch = 0;

  Future<String?> readSubmissionOperation() async {
    final session = _session;
    if (session == null) throw const ChatCloneFailure('录音会话已变化');
    final file = File('${session.path}/submission');
    if (!await file.exists()) return null;
    final operation = await file.readAsString();
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(operation)) {
      throw const ChatCloneFailure('训练提交记录不可用，请重新查询训练状态');
    }
    return operation;
  }

  Future<void> saveSubmissionOperation(String operation) async {
    final session = _session;
    final epoch = _epoch;
    if (session == null) throw const ChatCloneFailure('录音会话已变化');
    final file = File('${session.path}/submission');
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(operation, flush: true);
    if (epoch != _epoch) throw const ChatCloneFailure('录音会话已变化');
    await temporary.rename(file.path);
  }

  Future<void> clearPrevious() async {
    final epoch = ++_epoch;
    _session = null;
    _clips.clear();
    await _account.create(recursive: true);
    await for (final entry in _account.list(followLinks: false)) {
      if (entry is Directory &&
          entry.uri.pathSegments
              .where((s) => s.isNotEmpty)
              .last
              .startsWith('session_')) {
        await entry.delete(recursive: true);
      }
    }
    if (epoch != _epoch) throw const ChatCloneFailure('录音会话已变化');
    final id =
        '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
    final session = Directory('${_account.path}/session_$id');
    await session.create();
    if (epoch != _epoch) {
      await session.delete(recursive: true);
      throw const ChatCloneFailure('录音会话已变化');
    }
    _session = session;
  }

  Future<ChatCloneClip> stage(
    String questionId,
    Uint8List pcm, {
    int? effectiveVoiceMs,
  }) async {
    final session = _session;
    final epoch = _epoch;
    if (session == null ||
        pcm.isEmpty ||
        pcm.length.isOdd ||
        pcm.length > 1920000) {
      throw const ChatCloneFailure('录音数据不可用，请重新录制');
    }
    final id =
        '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
    final file = File('${session.path}/clip_$id.wav');
    final temporary = File('${file.path}.tmp');
    final audio = pcm16Wav(pcm);
    await temporary.writeAsBytes(audio, flush: true);
    if (epoch != _epoch) {
      if (await temporary.exists()) await temporary.delete();
      throw const ChatCloneFailure('录音会话已变化');
    }
    await temporary.rename(file.path);
    return ChatCloneClip(
      questionId: questionId,
      path: file.path,
      durationMs: pcm.length * 1000 ~/ 32000,
      effectiveVoiceMs: effectiveVoiceMs,
      byteSize: pcm.length + 44,
      audioSha256: sha256.convert(audio).toString(),
    );
  }

  bool _owns(ChatCloneClip clip) {
    final session = _session;
    return session != null &&
        File(clip.path).parent.path == session.path &&
        RegExp(r'^clip_[0-9]+_[0-9]+\.wav$')
            .hasMatch(clip.path.split('/').last);
  }

  Future<void> saveClip(ChatCloneClip clip) async {
    if (!_owns(clip) || !clip.valid) {
      throw const ChatCloneFailure('录音文件无效，请重新录制');
    }
    final bytes = await readClip(clip);
    if (bytes.length - 44 != clip.durationMs * 32 &&
        (bytes.length - 44) ~/ 32 != clip.durationMs) {
      throw const ChatCloneFailure('录音时长校验失败');
    }
    final epoch = _epoch;
    final next = {..._clips, clip.questionId: clip};
    final session = _session!;
    final file = File('${session.path}/manifest.json');
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'schemaVersion': 1,
        'clips': next.values
            .map(
              (c) => {
                'questionId': c.questionId,
                'path': c.path.split('/').last,
                'durationMs': c.durationMs,
                'effectiveVoiceMs': c.effectiveVoiceMs,
                if (c.comparisonProof != null)
                  'comparisonProof': c.comparisonProof,
                if (c.comparisonAttemptId != null)
                  'comparisonAttemptId': c.comparisonAttemptId,
                if (c.audioSha256 != null) 'audioSha256': c.audioSha256,
                'byteSize': c.byteSize,
                'codec': 'pcm_s16le',
                'sampleRate': 16000,
                'channels': 1,
              },
            )
            .toList(),
      }),
      flush: true,
    );
    if (epoch != _epoch) throw const ChatCloneFailure('录音会话已变化');
    await temporary.rename(file.path);
    _clips
      ..clear()
      ..addAll(next);
  }

  Future<Uint8List> readClip(ChatCloneClip clip) async {
    if (!_owns(clip)) throw const ChatCloneFailure('录音文件不可用');
    final type = await FileSystemEntity.type(clip.path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      throw const ChatCloneFailure('录音文件不可用');
    }
    final file = File(clip.path);
    final size = await file.length();
    if (size <= 44 || size > 1920044) throw const ChatCloneFailure('录音文件不可用');
    final bytes = await file.readAsBytes();
    final digest = clip.audioSha256;
    if (digest != null && sha256.convert(bytes).toString() != digest) {
      throw const ChatCloneFailure('录音文件已变化，请重新录制');
    }
    return bytes;
  }

  Future<void> discardClip(ChatCloneClip clip) async {
    if (!_owns(clip) || _clips[clip.questionId]?.path == clip.path) return;
    final file = File(clip.path);
    if (await file.exists()) await file.delete();
  }

  Future<void> discardSession() async {
    ++_epoch;
    final session = _session;
    _session = null;
    _clips.clear();
    if (session != null && await session.exists()) {
      await session.delete(recursive: true);
    }
  }
}

Uint8List pcm16Wav(Uint8List pcm) {
  final bytes = Uint8List(44 + pcm.length);
  final data = ByteData.sublistView(bytes);
  void text(int at, String value) =>
      bytes.setRange(at, at + value.length, value.codeUnits);
  text(0, 'RIFF');
  data.setUint32(4, pcm.length + 36, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 16000, Endian.little);
  data.setUint32(28, 32000, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, pcm.length, Endian.little);
  bytes.setRange(44, bytes.length, pcm);
  return bytes;
}
