import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/chat_clone_ports.dart';
import '../../domain/chat_clone_session.dart';
import 'chat_clone_state.dart';
export 'chat_clone_state.dart';

class ChatCloneController extends StateNotifier<ChatCloneState> {
  ChatCloneController({
    required this.modelId,
    required this.ports,
    required this.isCurrent,
    this.sameBatchReplaySupported = false,
    this.professional = false,
    this.comparisonBindingId,
  }) : super(const ChatCloneState());
  final String modelId;
  final ChatClonePorts ports;
  final bool Function() isCurrent;
  final bool sameBatchReplaySupported, professional;
  final String? comparisonBindingId;
  double _inputLevel = 0;
  void updateInputLevel(double value) => _inputLevel = value;

  ChatCloneSubmission? _submission;
  ChatCloneClip? _pendingComparison;
  int? _retakeIndex;
  bool get isRetaking => _retakeIndex != null;
  int _generation = 0;
  bool _held = false, _closing = false, _submissionUnknown = false;
  Future<void>? _closingFuture, _pauseFuture, _resumeFuture;
  ChatClonePhase? _closingPhase;
  bool _closed = false;
  Timer? _clock;
  final Stopwatch _elapsed = Stopwatch();
  bool get _current => mounted && !_closing && isCurrent();
  bool _owns(int token) => _current && token == _generation;

  void _set(ChatCloneState next) {
    if (_current) state = next;
  }

  String _message(Object error, String fallback) =>
      error is ChatCloneFailure ? error.message : fallback;

  Future<void> restore() async {
    final restoreDraft = ports.restoreDraft;
    if (!professional || restoreDraft == null || !_current) return;
    final draft = await restoreDraft();
    if (!_current || draft == null) return;
    _applyDraft(
      draft.bank,
      draft.clips
          .where(
            (clip) =>
                ports.compareVoiceprint == null ||
                (clip.comparisonProof != null &&
                    clip.comparisonAttemptId == comparisonBindingId),
          )
          .toList(),
    );
  }

  void _applyDraft(ChatCloneQuestionBank bank, List<ChatCloneClip> clips) {
    final byQuestion = {for (final clip in clips) clip.questionId: clip};
    final missing = bank.questions.indexWhere(
      (question) => !byQuestion.containsKey(question.id),
    );
    _set(
      state.copy(
        bank: bank,
        phase: missing < 0 ? ChatClonePhase.review : ChatClonePhase.paused,
        questionIndex: missing < 0 ? bank.questions.length : missing,
        clips: [
          for (final question in bank.questions)
            if (byQuestion[question.id] case final clip?) clip,
        ],
        elapsedMs: 0,
      ),
    );
  }

  Future<void> start() async {
    if (!_current ||
        !{ChatClonePhase.idle, ChatClonePhase.failed}.contains(state.phase)) {
      return;
    }
    final token = ++_generation;
    _set(const ChatCloneState(phase: ChatClonePhase.loading));
    try {
      await ports.stopPlayback();
      if (!_owns(token)) {
        return;
      }
      await ports.clearPrevious();
      if (!_owns(token)) {
        return;
      }
      final bank = await ports.loadQuestions(modelId);
      if (!_owns(token)) {
        return;
      }
      if (!bank.valid) throw const ChatCloneFailure('问题列表异常，请重试');
      await ports.saveBank?.call(bank);
      if (!_owns(token)) return;
      _set(state.copy(bank: bank));
      await _speak(token);
    } catch (error) {
      if (_owns(token)) {
        _set(
          state.copy(
            phase: ChatClonePhase.failed,
            error: _message(error, '加载问题失败，请重试'),
          ),
        );
      }
    }
  }

  Future<void> _speak(int token) async {
    if (!_owns(token) || state.question == null) {
      return;
    }
    _set(state.copy(phase: ChatClonePhase.speaking, error: '', elapsedMs: 0));
    try {
      await ports.playQuestion(state.question!);
      if (_owns(token)) _set(state.copy(phase: ChatClonePhase.ready));
    } catch (error) {
      if (_owns(token)) {
        _set(
          state.copy(
            phase: ChatClonePhase.speaking,
            error: _message(error, '问题播放失败，请重听问题'),
          ),
        );
      }
    }
  }

  Future<void> replay() async {
    if (!_current ||
        !(state.phase == ChatClonePhase.ready ||
            state.phase == ChatClonePhase.speaking && state.error.isNotEmpty)) {
      return;
    }
    final token = ++_generation;
    _set(state.copy(phase: ChatClonePhase.speaking, error: ''));
    try {
      await ports.stopPlayback();
      if (_owns(token)) await _speak(token);
    } catch (error) {
      if (_owns(token)) _set(state.copy(error: _message(error, '无法重听问题，请重试')));
    }
  }

  Future<void> beginHold() async {
    if (_pendingComparison != null) return;
    if (!_current || state.phase != ChatClonePhase.ready || _held) {
      return;
    }
    _held = true;
    final token = ++_generation;
    _set(state.copy(phase: ChatClonePhase.permission, error: ''));
    try {
      final allowed = await ports.requestMicrophone();
      if (!_owns(token)) {
        return;
      }
      if (!allowed || !_held) {
        _held = false;
        _set(
          state.copy(
            phase: ChatClonePhase.ready,
            error: allowed ? '' : '请允许麦克风权限后，重新按住录音',
          ),
        );
        return;
      }
      await ports.startRecording(state.question!.id);
      if (!_owns(token) || !_held) {
        await ports.cancelRecording();
        if (_owns(token)) _set(state.copy(phase: ChatClonePhase.ready));
        {
          return;
        }
      }
      _elapsed
        ..reset()
        ..start();
      _inputLevel = 0;
      _set(
        state.copy(
          phase: ChatClonePhase.recording,
          elapsedMs: 0,
          inputLevel: 0,
        ),
      );
      _clock = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (!_owns(token)) {
          _stopClock();
          return;
        }
        _set(
          state.copy(
            elapsedMs: _elapsed.elapsedMilliseconds.clamp(0, 60000),
            inputLevel: _inputLevel,
          ),
        );
        if (!professional && _elapsed.elapsedMilliseconds >= 60000) {
          unawaited(endHold());
        }
      });
    } catch (error) {
      if (!_owns(token)) return;
      _held = false;
      final cleaned = await _cancelSafely();
      if (_owns(token)) {
        _set(
          state.copy(
            phase: cleaned ? ChatClonePhase.ready : ChatClonePhase.paused,
            error: _message(error, '无法开始录音，请重试'),
          ),
        );
      }
    }
  }

  Future<void> endHold() async {
    _held = false;
    if (!_current || state.phase != ChatClonePhase.recording) {
      return;
    }
    _stopClock();
    final token = _generation;
    _set(state.copy(phase: ChatClonePhase.saving, error: ''));
    try {
      final clip = await ports.finishRecording();
      if (!_owns(token)) {
        return;
      }
      if (!(professional ? clip.validProfessional : clip.valid) ||
          clip.questionId != state.question!.id) {
        await ports.cancelRecording();
        if (_owns(token)) {
          _set(
            state.copy(
              phase: ChatClonePhase.ready,
              elapsedMs: 0,
              error: professional && clip.durationMs <= 5000
                  ? '录音需超过5秒，请重新按住录音'
                  : clip.durationMs < 5000
                  ? '录音不足5秒，请重新按住录音'
                  : '录音无效，请重新录音',
            ),
          );
        }
        return;
      }
      if (professional && ports.compareVoiceprint != null) {
        _pendingComparison = clip;
        await _comparePending(token);
        return;
      }
      await ports.saveClip(clip);
      if (!_owns(token)) {
        return;
      }
      if (professional) {
        _retakeIndex = null;
        _applyDraft(state.bank!, [...state.clips, clip]);
        if (state.phase != ChatClonePhase.review) await _speak(token);
        return;
      }
      final retake = _retakeIndex;
      final clips = retake == null ? [...state.clips, clip] : [...state.clips];
      if (retake != null) clips[retake] = clip;
      _retakeIndex = null;
      final next = retake == null
          ? state.questionIndex + 1
          : state.bank!.questions.length;
      _set(
        state.copy(
          clips: clips,
          questionIndex: next,
          elapsedMs: 0,
          phase: next == state.bank!.questions.length
              ? ChatClonePhase.review
              : ChatClonePhase.speaking,
        ),
      );
      if (state.phase != ChatClonePhase.review) await _speak(token);
    } catch (error) {
      if (!_owns(token)) return;
      final cleaned = await _cancelSafely();
      if (_owns(token)) {
        _set(
          state.copy(
            phase: cleaned ? ChatClonePhase.ready : ChatClonePhase.paused,
            error: _message(error, '保存录音失败，请重新录音'),
          ),
        );
      }
    }
  }

  Future<void> _comparePending(int token) async {
    final clip = _pendingComparison!;
    try {
      String? proof;
      var invalidAnswer = false, unavailable = false;
      try {
        proof = await ports.compareVoiceprint!(clip);
      } on ChatCloneInvalidAnswer {
        invalidAnswer = true;
      } catch (_) {
        unavailable = true;
      }
      if (!_owns(token)) return;
      if (proof == null) {
        _pendingComparison = null;
        await ports.cancelRecording();
        if (!_owns(token)) return;
        _set(
          state.copy(
            phase: ChatClonePhase.ready,
            elapsedMs: 0,
            inputLevel: 0,
            voiceprintRejected: !invalidAnswer && !unavailable,
            voiceprintUnavailable: unavailable,
            error: invalidAnswer ? '这段录音不可用，请重新按住录音' : '',
          ),
        );
        return;
      }
      final verified = clip.withComparisonProof(proof, comparisonBindingId);
      await ports.saveClip(verified);
      if (!_owns(token)) return;
      _pendingComparison = null;
      _retakeIndex = null;
      _applyDraft(state.bank!, [...state.clips, verified]);
      if (state.phase != ChatClonePhase.review) await _speak(token);
    } catch (error) {
      if (!_owns(token)) return;
      _pendingComparison = null;
      final cleaned = await _cancelSafely();
      if (_owns(token)) {
        _set(
          state.copy(
            phase: cleaned ? ChatClonePhase.ready : ChatClonePhase.paused,
            elapsedMs: 0,
            error: _message(error, '保存录音失败，请重新录音'),
          ),
        );
      }
    }
  }

  Future<void> cancelHold() async {
    _held = false;
    if (!_current ||
        !{
          ChatClonePhase.recording,
          ChatClonePhase.permission,
        }.contains(state.phase)) {
      return;
    }
    final token = ++_generation;
    _stopClock();
    _set(state.copy(phase: ChatClonePhase.saving));
    try {
      await ports.cancelRecording();
      if (_owns(token)) {
        _set(state.copy(phase: ChatClonePhase.ready, elapsedMs: 0));
      }
    } catch (error) {
      if (_owns(token)) {
        _set(
          state.copy(
            phase: ChatClonePhase.paused,
            error: _message(error, '停止录音失败，请稍后重试'),
          ),
        );
      }
    }
  }

  Future<void> pause() {
    return _pauseFuture ??= _pause().whenComplete(() => _pauseFuture = null);
  }

  Future<void> _pause() async {
    if (!_current ||
        {
          ChatClonePhase.idle,
          ChatClonePhase.failed,
          ChatClonePhase.review,
          ChatClonePhase.submitting,
          ChatClonePhase.succeeded,
          ChatClonePhase.paused,
        }.contains(state.phase)) {
      return;
    }
    final token = ++_generation;
    _held = false;
    _stopClock();
    _set(state.copy(phase: ChatClonePhase.paused, error: '', elapsedMs: 0));
    Object? failure;
    try {
      await ports.stopPlayback();
    } catch (error) {
      failure = error;
    }
    try {
      _pendingComparison = null;
      await ports.cancelRecording();
    } catch (error) {
      failure ??= error;
    }
    if (_owns(token) && failure != null) {
      _set(state.copy(error: _message(failure, '暂停录音失败，请稍后重试')));
    }
  }

  Future<void> resume() =>
      _resumeFuture ??= _resume().whenComplete(() => _resumeFuture = null);

  Future<void> _resume() async {
    await _pauseFuture;
    if (!_current || state.phase != ChatClonePhase.paused) {
      return;
    }
    if (state.bank == null) {
      _set(state.copy(phase: ChatClonePhase.failed));
      return;
    }
    final token = ++_generation;
    _set(state.copy(phase: ChatClonePhase.paused, error: ''));
    if (!await _cancelSafely()) {
      if (_owns(token)) _set(state.copy(error: '停止录音失败，请稍后重试'));
      {
        return;
      }
    }
    if (_owns(token)) await _speak(token);
  }

  Future<bool> _cancelSafely() async {
    try {
      await ports.cancelRecording();
      return true;
    } catch (_) {
      return false;
    }
  }

  bool get canRestart =>
      _current &&
      state.phase == ChatClonePhase.review &&
      _submission == null &&
      !_submissionUnknown;

  Future<void> retake(String questionId) async {
    if (!canRestart) return;
    final index = state.bank!.questions.indexWhere((q) => q.id == questionId);
    if (index < 0 || index >= state.clips.length) return;
    final token = ++_generation;
    _retakeIndex = index;
    _set(
      state.copy(
        phase: ChatClonePhase.speaking,
        questionIndex: index,
        error: '',
        elapsedMs: 0,
      ),
    );
    try {
      await ports.stopPlayback();
      if (_owns(token)) await _speak(token);
    } catch (_) {
      if (_owns(token)) {
        _set(state.copy(phase: ChatClonePhase.paused, error: '无法停止回听，请重试'));
      }
    }
  }

  Future<void> cancelRetake() async {
    if (!_current || !isRetaking || state.phase == ChatClonePhase.saving) {
      return;
    }
    final token = ++_generation;
    _held = false;
    _stopClock();
    _set(state.copy(phase: ChatClonePhase.paused));
    try {
      await ports.stopPlayback();
      await ports.cancelRecording();
      if (!_owns(token)) return;
      _pendingComparison = null;
      _retakeIndex = null;
      _set(
        state.copy(
          phase: ChatClonePhase.review,
          questionIndex: state.bank!.questions.length,
          error: '',
          elapsedMs: 0,
        ),
      );
    } catch (_) {
      if (_owns(token)) _set(state.copy(error: '无法停止补录，请重试'));
    }
  }

  Future<void> restart() async {
    if (!canRestart) return;
    ++_generation;
    _retakeIndex = null;
    _set(const ChatCloneState());
    await start();
  }

  /// Returns the transient notice for an unconfirmed professional submission.
  Future<String?> submit() async {
    if (!_current ||
        state.phase != ChatClonePhase.review ||
        (_submissionUnknown && !sameBatchReplaySupported)) {
      return null;
    }
    if (state.overCapacity) {
      _set(state.copy(error: '录音总大小超过5MiB，请重新开始录制'));
      return null;
    }
    final bank = state.bank;
    if (bank == null ||
        state.clips.length != bank.questions.length ||
        state.clips.indexed.any(
          (item) =>
              !item.$2.valid ||
              item.$2.questionId != bank.questions[item.$1].id,
        )) {
      _set(state.copy(error: '录音不完整，请重新开始'));
      return null;
    }
    final token = ++_generation;
    _set(state.copy(phase: ChatClonePhase.submitting, error: ''));
    try {
      await ports.stopPlayback();
      if (!_owns(token)) {
        return null;
      }
      final result = await ports.generate(
        _submission ??= ChatCloneSubmission(
          modelId: modelId,
          bank: bank,
          clips: state.clips,
        ),
      );
      if (!_owns(token)) {
        return null;
      }
      if (result == ChatCloneGenerationResult.succeeded) {
        _set(state.copy(phase: ChatClonePhase.succeeded));
      } else {
        _submissionUnknown = true;
        _set(
          state.copy(
            phase: ChatClonePhase.review,
            error: result == ChatCloneGenerationResult.processing
                ? '音色正在生成，可稍后重试原批次'
                : '生成结果暂未确认，请勿重复提交',
          ),
        );
      }
    } catch (error) {
      if (!_owns(token)) {
        return null;
      }
      // Only a classified business failure is safe to retry. Transport failure
      // may have reached the server and must not repeat a generation operation.
      _submissionUnknown = error is! ChatCloneFailure;
      final message = _message(
        error,
        sameBatchReplaySupported
            ? '生成结果暂未确认，可稍后重试原批次'
            : '生成结果暂未确认，请勿重复提交',
      );
      final useNotice =
          professional && sameBatchReplaySupported && _submissionUnknown;
      _set(
        state.copy(
          phase: ChatClonePhase.review,
          error: useNotice ? '' : message,
        ),
      );
      return useNotice ? message : null;
    }
    return null;
  }

  void _stopClock() {
    _clock?.cancel();
    _clock = null;
    _elapsed.stop();
  }

  Future<void> close() {
    if (_closed) return Future.value();
    if (!_closing) {
      _closingPhase = state.phase;
      _closing = true;
      ++_generation;
      _held = false;
      _stopClock();
    }
    return _closingFuture ??= _close().whenComplete(
      () => _closingFuture = null,
    );
  }

  Future<void> _close() async {
    await _pauseFuture;
    Object? failure;
    StackTrace? failureStack;
    try {
      await ports.stopPlayback();
    } catch (error, stack) {
      failure = error;
      failureStack = stack;
    }
    // Capture must release even when playback cleanup failed. Keep closing
    // state after failure so no operation restarts media, but allow close retry.
    try {
      await ports.cancelRecording();
    } catch (error, stack) {
      failure ??= error;
      failureStack ??= stack;
    }
    if (failure != null) Error.throwWithStackTrace(failure, failureStack!);
    if (!professional &&
        _closingPhase != ChatClonePhase.submitting &&
        _closingPhase != ChatClonePhase.review &&
        !_submissionUnknown) {
      await ports.discardSession();
    }
    _closed = true;
  }

  @override
  void dispose() {
    _stopClock();
    unawaited(close().catchError((Object _) {}));
    super.dispose();
  }
}
