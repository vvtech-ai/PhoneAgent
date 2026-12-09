import '../../domain/chat_clone_session.dart';

enum ChatClonePhase {
  idle,
  loading,
  speaking,
  ready,
  permission,
  recording,
  saving,
  paused,
  review,
  submitting,
  succeeded,
  failed,
}

class ChatCloneState {
  const ChatCloneState({
    this.phase = ChatClonePhase.idle,
    this.bank,
    this.questionIndex = 0,
    this.clips = const [],
    this.error = '',
    this.elapsedMs = 0,
    this.inputLevel = 0,
    this.voiceprintRejected = false,
    this.voiceprintUnavailable = false,
  });
  final ChatClonePhase phase;
  final ChatCloneQuestionBank? bank;
  final int questionIndex, elapsedMs;
  final List<ChatCloneClip> clips;
  final String error;
  final double inputLevel;
  final bool voiceprintRejected, voiceprintUnavailable;
  static const maxTotalAudioBytes = 5 * 1024 * 1024;
  int get totalAudioBytes =>
      clips.fold(0, (total, clip) => total + clip.byteSize);
  bool get overCapacity => totalAudioBytes > maxTotalAudioBytes;
  ChatCloneQuestion? get question =>
      bank != null && questionIndex < bank!.questions.length
      ? bank!.questions[questionIndex]
      : null;
  ChatCloneState copy({
    ChatClonePhase? phase,
    ChatCloneQuestionBank? bank,
    int? questionIndex,
    List<ChatCloneClip>? clips,
    String? error,
    int? elapsedMs,
    double? inputLevel,
    bool? voiceprintRejected,
    bool? voiceprintUnavailable,
  }) => ChatCloneState(
    phase: phase ?? this.phase,
    bank: bank ?? this.bank,
    questionIndex: questionIndex ?? this.questionIndex,
    clips: clips == null ? this.clips : List.unmodifiable(clips),
    error: error ?? this.error,
    elapsedMs: elapsedMs ?? this.elapsedMs,
    inputLevel: inputLevel ?? this.inputLevel,
    voiceprintUnavailable:
        voiceprintUnavailable ??
        ((phase ?? this.phase) == ChatClonePhase.ready &&
            this.voiceprintUnavailable),
    voiceprintRejected:
        voiceprintRejected ??
        ((phase ?? this.phase) == ChatClonePhase.ready &&
            this.voiceprintRejected),
  );
}
