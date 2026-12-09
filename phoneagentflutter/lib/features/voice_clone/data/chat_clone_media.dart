import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../../../core/audio/pcm_capture.dart';
import '../../../core/audio/pcm_playback_queue.dart';
import '../../conversation/data/voice/task_tts_playback.dart';
import '../../conversation/domain/voice/voice_gateway_event.dart';
import '../domain/chat_clone_session.dart';
import '../domain/clone_preview_player.dart';
import 'local_chat_clone_recordings.dart';
import 'question_audio_cache.dart';

/// One bounded local recording, independent of ASR and identity authentication.
class ChatCloneRecorder {
  ChatCloneRecorder({
    required this.createCapture,
    required this.recordings,
    this.onInterrupted,
    this.onLevel,
  });
  final PcmCapture Function() createCapture;
  final void Function()? onInterrupted;
  final void Function(double)? onLevel;
  final LocalChatCloneRecordings recordings;
  _Recording? _active;
  ChatCloneClip? _pending;

  Future<void> startRecording(String questionId) async {
    if (_active != null) throw const ChatCloneFailure('录音设备正在使用');
    final run = _Recording(createCapture(), questionId);
    _active = run;
    try {
      await run.capture.start();
      if (run.stopping || !identical(run, _active)) {
        await run.capture.stop();
        throw const ChatCloneFailure('录音已取消');
      }
      run.pump = _read(run);
    } catch (_) {
      await run.capture.stop();
      if (identical(run, _active)) _active = null;
      rethrow;
    }
  }

  Future<void> _read(_Recording run) async {
    try {
      while (!run.stopping && run.length < 1920000) {
        final bytes = await run.capture.read();
        if (run.stopping) break;
        if (bytes == null) {
          run.failed = true;
          break;
        }
        if (bytes.isEmpty || bytes.length.isOdd) {
          throw StateError('Invalid PCM');
        }
        final remaining = 1920000 - run.length;
        final accepted = bytes.length > remaining
            ? bytes.sublist(0, remaining)
            : bytes;
        run.measure(accepted);
        onLevel?.call(run.level);
        run.bytes.add(accepted);
        run.length += accepted.length;
      }
      if (!run.stopping) await run.capture.stop();
    } catch (_) {
      if (!run.stopping) run.failed = true;
      // Device failure must release hardware even before the user's next gesture.
      try {
        await run.capture.stop();
      } catch (_) {
        run.failed = true;
      }
    } finally {
      if (run.failed && !run.stopping && identical(_active, run)) {
        onInterrupted?.call();
      }
    }
  }

  Future<ChatCloneClip> finishRecording() {
    final run = _active;
    if (run == null) throw const ChatCloneFailure('没有可保存的录音');
    return run.finishing ??= _finish(run);
  }

  Future<ChatCloneClip> _finish(_Recording run) async {
    run.stopping = true;
    await run.capture.stop();
    await run.pump;
    if (run.failed || run.cancelled) throw const ChatCloneFailure('录音中断，请重新录制');
    final clip = await recordings.stage(
      run.questionId,
      run.bytes.takeBytes(),
      effectiveVoiceMs: run.voicedMs,
    );
    if (run.cancelled) {
      await recordings.discardClip(clip);
      throw const ChatCloneFailure('录音已取消');
    }
    _pending = clip;
    if (identical(run, _active)) _active = null;
    return clip;
  }

  Future<void> cancelRecording() async {
    final run = _active;
    if (run != null) {
      run.cancelled = true;
      run.stopping = true;
      await run.capture.stop();
      await run.pump;
      if (identical(run, _active)) _active = null;
    }
    final pending = _pending;
    _pending = null;
    if (pending != null) await recordings.discardClip(pending);
  }
}

class _Recording {
  _Recording(this.capture, this.questionId);
  final PcmCapture capture;
  final String questionId;
  final bytes = BytesBuilder(copy: false);
  int length = 0;
  int _energy = 0, _sum = 0, _samples = 0, _voicedSamples = 0;
  bool _lastWindowVoiced = false;
  double level = 0;

  int get voicedMs {
    final partialVoiced = _samples < 80 ? _lastWindowVoiced : _hasSignal;
    final finalSamples = partialVoiced ? _samples : 0;
    return ((_voicedSamples + finalSamples) / 16).ceil();
  }

  double get _variance {
    if (_samples == 0) return 0;
    final mean = _sum / _samples;
    return max(0, _energy / _samples - mean * mean);
  }

  bool get _hasSignal => _variance >= 8100;

  // Measure AC energy in 20 ms windows. A fixed zero-crossing band can
  // reject real speech components even when they carry sufficient energy.
  void measure(Uint8List pcm) {
    final data = ByteData.sublistView(pcm);
    for (var offset = 0; offset < pcm.length; offset += 2) {
      final sample = data.getInt16(offset, Endian.little);
      _sum += sample;
      _energy += sample * sample;
      if (++_samples != 320) continue;
      _lastWindowVoiced = _hasSignal;
      if (_lastWindowVoiced) _voicedSamples += 320;
      final rms = sqrt(_variance);
      level = level * .65 + (rms / 3800).clamp(0.0, 1.0) * .35;
      _energy = _sum = _samples = 0;
    }
  }

  bool stopping = false, cancelled = false, failed = false;
  Future<void>? pump;
  Future<ChatCloneClip>? finishing;
}

/// Shares existing TTS/preview implementations and their native audio leases.
class ChatCloneMedia {
  ChatCloneMedia({
    required this.createPlayback,
    required this.promptConfiguration,
    required this.preview,
    required this.recordings,
    this.questionAudioCache,
  });
  final Future<TaskTtsPlayback> Function() createPlayback;
  final Future<({Uri endpoint, String modelId, String speaker})> Function()
  promptConfiguration;
  final QuestionAudioCache? questionAudioCache;
  final ClonePreviewPlayer preview;
  final LocalChatCloneRecordings recordings;
  TaskTtsPlayback? _playback;
  ChatCloneClip? _previewClip;
  Stream<Duration> get positions => preview is SeekableClonePreviewPlayer
      ? (preview as SeekableClonePreviewPlayer).positions
      : const Stream.empty();
  Future<void> seekClip(Duration position) async {
    final clip = _previewClip;
    if (clip == null || preview is! SeekableClonePreviewPlayer) return;
    await (preview as SeekableClonePreviewPlayer).seek(
      Duration(milliseconds: position.inMilliseconds.clamp(0, clip.durationMs)),
    );
  }

  int _generation = 0;

  Future<void> playQuestion(ChatCloneQuestion question) async {
    final stopping = stopPlayback();
    final generation = _generation;
    await stopping;
    _requireCurrent(generation);
    final config = await promptConfiguration();
    _requireCurrent(generation);
    final cache = questionAudioCache;
    final key = cache != null && config.modelId.isNotEmpty
        ? QuestionAudioCache.key(
            config.endpoint,
            question.text,
            config.modelId,
            config.speaker,
          )
        : null;
    if (key != null) {
      final hit = await cache?.open(key);
      if (hit != null && await _playCached(hit, generation)) return;
    }

    _requireCurrent(generation);
    final writer = key == null ? null : await cache?.begin(key);
    StreamSubscription<VoiceGatewayEvent>? subscription;
    var cacheable = false;
    var matchedVoice = false;
    var capturedBytes = 0;
    try {
      final playback = await _startPlayback(generation);
      if (writer != null) {
        subscription = playback.tts.events.listen((event) {
          if (event is VoiceSynthesisStarted) {
            matchedVoice =
                event.generation != null &&
                event.modelId == config.modelId &&
                event.voiceCode == config.speaker;
          } else if (event is VoicePcmChunk && matchedVoice) {
            writer.append(event.bytes);
            capturedBytes += event.bytes.length;
          }
        });
      }
      await playback.start(
        config.endpoint,
        text: question.text,
        speaker: config.speaker,
      );
      final result = await playback.finished;
      _requireCurrent(generation);
      if (result != PcmPlaybackPhase.drained ||
          playback.softTimeout ||
          playback.audioBytes == 0) {
        throw const ChatCloneFailure('问题播放失败，请重听问题');
      }
      cacheable =
          playback.synthesisComplete &&
          matchedVoice &&
          capturedBytes == playback.audioBytes;
      if (identical(_playback, playback)) _playback = null;
    } finally {
      await subscription?.cancel();
      await writer?.finish(publish: cacheable && generation == _generation);
    }
  }

  Future<bool> _playCached(CachedQuestionAudio hit, int generation) async {
    try {
      final playback = await _startPlayback(generation);
      await playback.playCached(hit.read());
      final result = await playback.finished;
      _requireCurrent(generation);
      if (result == PcmPlaybackPhase.drained && playback.audioBytes > 0) {
        if (identical(_playback, playback)) _playback = null;
        return true;
      }
      if (playback.audioBytes > 0) {
        throw const ChatCloneFailure('问题播放失败，请重听问题');
      }
      await playback.cancel();
      return false;
    } finally {
      hit.close();
    }
  }

  Future<TaskTtsPlayback> _startPlayback(int generation) async {
    _requireCurrent(generation);
    final playback = await createPlayback();
    if (generation != _generation) {
      await playback.cancel();
      _requireCurrent(generation);
    }
    _playback = playback;
    return playback;
  }

  void _requireCurrent(int generation) {
    if (generation != _generation) {
      throw const ChatCloneFailure('问题播放已取消');
    }
  }

  Future<void> playClip(ChatCloneClip clip) async {
    await stopPlayback();
    final generation = _generation;
    final bytes = await recordings.readClip(clip);
    if (generation != _generation) return;
    _previewClip = clip;
    try {
      await preview.play(bytes);
    } finally {
      if (generation == _generation) _previewClip = null;
    }
  }

  Future<void> stopPlayback() async {
    ++_generation;
    _previewClip = null;
    final playback = _playback;
    _playback = null;
    await Future.wait([
      if (playback != null) playback.cancel(),
      preview.stop(),
    ]);
  }
}
