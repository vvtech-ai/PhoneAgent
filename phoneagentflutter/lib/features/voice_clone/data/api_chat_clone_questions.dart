import '../../../core/network/account_api.dart';
import '../domain/chat_clone_session.dart';

/// Complete immutable snapshot: reject malformed rows instead of filtering or
/// sorting them into a different question-to-recording association.
class ApiChatCloneQuestions {
  const ApiChatCloneQuestions(this.api);
  final AccountApi api;
  static const path = 'api/account/settings/voice-clone/drama-demo/questions';

  Future<ChatCloneQuestionBank> load(
    String modelId, {
    String? trainingId,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(modelId)) {
      throw const ChatCloneFailure('语音模型信息无效，请重新进入');
    }
    final data = AccountApi.object(
      await api.request(
        trainingId == null
            ? path
            : 'api/account/settings/voice-clone/professional/v2/questions',
        query: {
          'modelId': modelId,
          if (trainingId != null) 'trainingId': trainingId,
        },
      ),
    );
    final id = data['questionBankId'];
    final version = data['version'];
    final rows = data['questions'];
    if (data['modelId'] != modelId ||
        id is! String ||
        id.trim().isEmpty ||
        version is! String ||
        version.trim().isEmpty ||
        data['minDurationSeconds'] is! int ||
        data['minDurationSeconds'] != 5 ||
        data['maxDurationSeconds'] is! int ||
        data['maxDurationSeconds'] != 60 ||
        data['maxTotalAudioBytes'] is! int ||
        data['maxTotalAudioBytes'] != 5242880 ||
        rows is! List ||
        rows.isEmpty ||
        rows.length > 20) {
      throw const ChatCloneFailure('聊天题库内容不可用，请稍后重试');
    }
    final questions = <ChatCloneQuestion>[];
    final seen = <String>{};
    for (var index = 0; index < rows.length; index++) {
      final row = AccountApi.object(rows[index]);
      final key = row['questionId'];
      final text = row['text'];
      final title = row['title'];
      if (key is! String ||
          key.trim().isEmpty ||
          !seen.add(key) ||
          text is! String ||
          text.trim().isEmpty ||
          title is! String ||
          title.trim().isEmpty ||
          row['sequenceNo'] is! int ||
          row['sequenceNo'] != index + 1) {
        throw const ChatCloneFailure('聊天题库内容不完整，请稍后重试');
      }
      questions.add(ChatCloneQuestion(id: key, text: text, title: title));
    }
    return ChatCloneQuestionBank(
      id: id,
      version: version,
      questions: questions,
    );
  }
}
