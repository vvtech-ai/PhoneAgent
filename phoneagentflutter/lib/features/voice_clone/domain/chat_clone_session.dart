/// One immutable server question-bank snapshot for this recording session.
class ChatCloneQuestion {
  const ChatCloneQuestion({
    required this.id,
    required this.text,
    this.title = '',
  });
  final String id, text, title;
}

class ChatCloneQuestionBank {
  ChatCloneQuestionBank({
    required this.id,
    required this.version,
    required List<ChatCloneQuestion> questions,
  }) : questions = List.unmodifiable(questions);
  final String id, version;
  final List<ChatCloneQuestion> questions;
  bool get valid =>
      id.isNotEmpty &&
      version.isNotEmpty &&
      questions.isNotEmpty &&
      questions.every((q) => q.id.isNotEmpty && q.text.trim().isNotEmpty) &&
      questions.map((q) => q.id).toSet().length == questions.length;
}

class ChatCloneClip {
  const ChatCloneClip({
    required this.questionId,
    required this.path,
    required this.durationMs,
    this.effectiveVoiceMs,
    this.comparisonProof,
    this.comparisonAttemptId,
    this.audioSha256,
    int? byteSize,
  }) : byteSize = byteSize ?? durationMs * 32 + 44;
  final String questionId, path;
  final int byteSize;

  /// Actual recorded media duration, not rounded UI seconds.
  final int durationMs;
  final int? effectiveVoiceMs;
  final String? comparisonProof, comparisonAttemptId;
  final String? audioSha256;
  bool get validProfessional => valid && durationMs > 5000;

  ChatCloneClip withComparisonProof(String proof, String? attemptId) =>
      ChatCloneClip(
        questionId: questionId,
        path: path,
        durationMs: durationMs,
        byteSize: byteSize,
        effectiveVoiceMs: effectiveVoiceMs,
        comparisonProof: proof,
        comparisonAttemptId: attemptId,
        audioSha256: audioSha256,
      );
  bool get valid =>
      path.isNotEmpty && durationMs >= 5000 && durationMs <= 60000;
}

class ChatCloneDraft {
  const ChatCloneDraft(this.bank, this.clips);
  final ChatCloneQuestionBank bank;
  final List<ChatCloneClip> clips;
}

class ChatCloneSubmission {
  ChatCloneSubmission({
    required this.modelId,
    required this.bank,
    required List<ChatCloneClip> clips,
  }) : clips = List.unmodifiable(clips);
  final String modelId;
  final ChatCloneQuestionBank bank;
  final List<ChatCloneClip> clips;
}

enum ChatCloneGenerationResult { succeeded, processing, unknown }

/// Only local, safe messages may cross this boundary.
class ChatCloneFailure implements Exception {
  const ChatCloneFailure(this.message);
  final String message;
}
