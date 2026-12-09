import 'chat_clone_session.dart';

class ChatCloneInvalidAnswer implements Exception {
  const ChatCloneInvalidAnswer();
}

/// Adapters own actual audio completion and sample-bounded recording files.
class ChatClonePorts {
  const ChatClonePorts({
    required this.clearPrevious,
    required this.loadQuestions,
    required this.playQuestion,
    required this.stopPlayback,
    required this.requestMicrophone,
    required this.startRecording,
    required this.finishRecording,
    required this.cancelRecording,
    required this.saveClip,
    required this.generate,
    required this.discardSession,
    this.restoreDraft,
    this.compareVoiceprint,
    this.saveBank,
  });
  final Future<void> Function() clearPrevious,
      stopPlayback,
      cancelRecording,
      discardSession;
  final Future<ChatCloneQuestionBank> Function(String modelId) loadQuestions;
  final Future<ChatCloneDraft?> Function()? restoreDraft;
  final Future<void> Function(ChatCloneQuestionBank bank)? saveBank;
  final Future<void> Function(ChatCloneQuestion question) playQuestion;
  final Future<bool> Function() requestMicrophone;
  final Future<void> Function(String questionId) startRecording;
  final Future<ChatCloneClip> Function() finishRecording;
  final Future<void> Function(ChatCloneClip clip) saveClip;

  /// Returns the server proof, or null for a confirmed mismatch.
  /// Throws on service failure so the same clip can be retried.
  final Future<String?> Function(ChatCloneClip clip)? compareVoiceprint;
  final Future<ChatCloneGenerationResult> Function(
    ChatCloneSubmission submission,
  )
  generate;
}
