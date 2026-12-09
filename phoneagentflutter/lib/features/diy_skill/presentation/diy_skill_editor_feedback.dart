part of 'diy_skill_editor_page.dart';

extension _DiySkillEditorFeedback on _DiySkillEditorPageState {
  bool get _hasQuestion =>
      _reviewing ? _refineQuestion != null : _question.isNotEmpty;

  List<Map<String, String>> _submittedTurns(String? question) => [
    ..._clarifications,
    if (question != null &&
        question.isNotEmpty &&
        _answer.text.trim().isNotEmpty)
      {'question': question, 'answer': _answer.text},
  ];

  void _clearClarification() {
    _question = '';
    _refineQuestion = null;
    _clarifications = const [];
    _answer.clear();
  }

  Widget _submittedRequest(String label, String text) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFE9EDF2),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF607087)),
        ),
        SelectableText(
          text,
          style: const TextStyle(fontSize: 15, height: 1.65),
        ),
      ],
    ),
  );

  Widget _clarificationInput(String question, GlobalKey key) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final turn in _clarifications)
        _submittedRequest(turn['question']!, turn['answer']!),
      Semantics(
        key: key,
        liveRegion: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFEDF5FF),
            border: Border.all(color: const Color(0xFFD6E7FF)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  question,
                  style: const TextStyle(
                    color: Color(0xFF305078),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.65,
                  ),
                ),
                Semantics(
                  label: question,
                  child: _field(
                    question,
                    _answer,
                    showLabel: false,
                    lines: 2,
                    focus: _answerFocus,
                    readOnly: _busy || _proposal != null,
                    hint: '补充一句即可',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _unappliedSupplementNotice() => Semantics(
    key: _saveErrorKey,
    liveRegion: true,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFFFFF2F0),
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          '补充描述还未应用，请先更新规则，或清空补充描述。',
          style: TextStyle(
            color: Color(0xFFB33434),
            fontSize: 14,
            height: 1.65,
          ),
        ),
      ),
    ),
  );

  void _dismissKeyboard() => FocusScope.of(context).unfocus();
}
