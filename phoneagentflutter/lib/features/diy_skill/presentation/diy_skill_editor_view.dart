part of 'diy_skill_editor_page.dart';

const _templateDescriptions = {
  '销售沟通': '介绍产品、了解意向、沟通下一步',
  '日常通知': '说明安排、确认知悉、记录问题',
  '预约服务': '询问条件、确认安排、记录结果',
};

extension _DiySkillEditorView on _DiySkillEditorPageState {
  Widget _buildTemplateDialog(BuildContext dialog) => NativeBusinessDialog(
    title: '选择一个模板',
    optionList: true,
    confirmLabel: '',
    onConfirm: null,
    onClose: () => Navigator.pop(dialog),
    actions: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final name in _templates.keys)
          DiySkillDialogOption(
            title: name,
            description: _templateDescriptions[name]!,
            icon: Icons.description_outlined,
            onPressed: () => Navigator.pop(dialog, name),
          ),
      ],
    ),
  );

  Widget _buildEditor(BuildContext context) => PopScope(
    canPop: _leaving || (!_hasUnsavedEdits && !_busy),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _exit();
    },
    child: Scaffold(
      body: NativePageBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              NativePageHeader(
                title: _reviewing ? '查看规则' : '创建 Skill',
                onBack: _exit,
              ),
              if (_busy && !_refining) const LinearProgressIndicator(),
              Expanded(child: _editorScroll(context)),
              DiySkillFooter(
                children: _reviewing
                    ? [
                        NativeGradientAction(
                          label: '保存 Skill',
                          onPressed: _busy ? null : _save,
                        ),
                      ]
                    : [
                        NativeGradientAction(
                          label: _busy ? '正在整理规则…' : '生成规则',
                          onPressed:
                              _busy ||
                                  (_hasQuestion ? _answer : _description).text
                                      .trim()
                                      .isEmpty
                              ? null
                              : _generate,
                        ),
                        TextButton(
                          onPressed: _busy ? null : _selectTemplate,
                          child: const Text('使用现成模板'),
                        ),
                      ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _editorScroll(BuildContext context) {
    final scroll = SingleChildScrollView(
      key: ValueKey(_reviewing),
      controller: _scroll.controller(_reviewing),
      dragStartBehavior: DragStartBehavior.down,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _reviewing ? _review(context) : _describe(context),
      ),
    );
    return Listener(
      onPointerDown: (_) => _scroll.interacted(),
      onPointerSignal: (_) => _scroll.interacted(),
      child: scroll,
    );
  }

  List<Widget> _describe(BuildContext context) => [
    const Align(
      alignment: Alignment.centerLeft,
      child: CircleAvatar(
        backgroundColor: Color(0xFFE7F1FF),
        foregroundColor: Color(0xFF0A84FF),
        child: Icon(Icons.auto_awesome_outlined),
      ),
    ),
    const SizedBox(height: 12),
    Text(
      '想让助手帮你做什么？',
      style: TextStyle(
        fontSize: MediaQuery.sizeOf(context).width <= 360 ? 23 : 25,
        fontWeight: FontWeight.w700,
        height: 1.45,
        letterSpacing: -0.5,
        color: const Color(0xFF202936),
      ),
    ),
    const SizedBox(height: 10),
    const Text(
      '说说任务和要求，AI 帮你整理成规则。',
      style: TextStyle(fontSize: 14, height: 1.65, color: Color(0xFF607087)),
    ),
    const SizedBox(height: 24),
    if (_hasQuestion && !_restoredDescriptionEditable)
      _submittedRequest('你的需求', _description.text)
    else ...[
      Row(
        children: [
          const Expanded(child: Text('描述你的需求', style: _diyFieldLabelStyle)),
          TextButton(
            onPressed: _busy || _hasQuestion ? null : _nextExample,
            child: const Text('换一个'),
          ),
        ],
      ),
      Semantics(
        label: '描述你的需求',
        child: _field(
          '描述你的需求',
          _description,
          lines: 4,
          showLabel: false,
          readOnly: _busy,
          hint: '描述你希望助手完成的任务和要求',
          counter: _characterCount(_description.text, _descriptionLimit),
        ),
      ),
      const SizedBox(height: 8),
      const Text('可以直接修改示例，也可以写自己的需求。'),
    ],
    if (_question.isNotEmpty) ...[
      _clarificationInput(_question, _generateQuestionKey),
    ],
  ];

  List<Widget> _review(BuildContext context) => [
    if (_unappliedSupplement) ...[
      _unappliedSupplementNotice(),
      const SizedBox(height: 16),
    ],
    if (_reviewStatus.isNotEmpty) ...[
      Semantics(
        key: _reviewStatusKey,
        liveRegion: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _diyReviewAccentSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              spacing: 7,
              children: [
                const Icon(
                  Icons.auto_awesome_outlined,
                  size: 17,
                  color: _diyReviewAccent,
                ),
                Expanded(
                  child: Text(
                    _reviewStatus,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color: _diyReviewAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 18),
    ],
    _field('Skill 名称', _name, counter: _characterCount(_name.text, _nameLimit)),
    const SizedBox(height: 16),
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Skill 规则',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: () => _hasQuestion
                  ? _reveal(_refineQuestionKey, _answerFocus)
                  : _reveal(_supplementFieldKey, _supplementFocus),
              child: const Text('补充描述'),
            ),
            TextButton(
              onPressed: _fieldsLocked ? null : _toggleRuleEditing,
              child: Text(_editingRules ? '完成编辑' : '直接修改'),
            ),
          ],
        ),
      ],
    ),
    DecoratedBox(
      decoration: NativeCardStyle.decoration,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: _editingRules
            ? Semantics(
                label: 'Skill 规则',
                child: _field(
                  'Skill 规则',
                  _rules,
                  key: _rulesFieldKey,
                  showLabel: false,
                  embedded: true,
                  focus: _rulesFocus,
                  lines: 8,
                  counter: _characterCount(_normalizedRules, diyRuleLimit),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  DiySkillRulesText(
                    _rules.text.isEmpty ? '请填写 Skill 规则' : _rules.text,
                  ),
                  Text(
                    _characterCount(_normalizedRules, diyRuleLimit),
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
      ),
    ),
    const SizedBox(height: 8),
    const AiContentNotice.light(),
    const SizedBox(height: 16),
    DecoratedBox(
      decoration: NativeCardStyle.decoration,
      child: Padding(
        key: _openingFieldKey,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field(
              '任务开场白',
              _opening,
              lines: 2,
              counter: _characterCount(_opening.text, _openingLimit),
            ),
            const SizedBox(height: 8),
            const Text(
              '向你说明用途并引导本次任务。',
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: Color(0xFF607087),
              ),
            ),
          ],
        ),
      ),
    ),
    const SizedBox(height: 16),
    const Divider(),
    const SizedBox(height: 8),
    if (_hasQuestion)
      _submittedRequest('你的补充', _supplement.text)
    else
      _field(
        '或者，告诉 AI 怎么改',
        _supplement,
        key: _supplementFieldKey,
        focus: _supplementFocus,
        readOnly: _proposal != null,
        lines: 2,
        hint: '例如：语气自然一点，对方拒绝就结束。',
        counter: _characterCount(_supplement.text, _supplementLimit),
      ),
    if (!_hasQuestion) const SizedBox(height: 10),
    if (_refineQuestion case final question?) ...[
      _clarificationInput(question, _refineQuestionKey),
      const SizedBox(height: 10),
    ],
    KeyedSubtree(key: _operationAreaKey, child: _updateRulesButton()),
    if (_proposal case final proposal?) ...[
      const SizedBox(height: 16),
      DiySkillProposalCard(
        key: _proposalKey,
        reason: proposal['reason']!,
        rules: proposal['rules']!,
        onKeep: _busy ? null : _rejectProposal,
        onAdopt: _busy ? null : _adoptProposal,
      ),
    ],
    if (_undo != null && _proposal == null)
      TextButton(
        onPressed: _busy ? null : _undoUpdate,
        child: const Text('撤销上次 AI 修改'),
      ),
  ];

  Widget _updateRulesButton() {
    final enabled =
        !_busy &&
        _proposal == null &&
        (_hasQuestion ? _answer : _supplement).text.trim().isNotEmpty;
    return Opacity(
      opacity: enabled ? 1 : .46,
      child: TextButton(
        key: const ValueKey('diy-update-rules'),
        onPressed: enabled ? _refine : null,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          backgroundColor: _diyReviewAccentSurface,
          disabledBackgroundColor: _diyReviewAccentSurface,
          foregroundColor: _diyReviewAccent,
          disabledForegroundColor: _diyReviewAccent,
          side: const BorderSide(color: Color(0xFFD7E8FF)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: AndroidBundledFont.apply(
            const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 7,
          children: [
            if (_refining)
              const SizedBox.square(
                dimension: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF087FFF),
                  backgroundColor: Color(0xFFD2E5FF),
                ),
              ),
            Text(_refining ? '正在修改…' : '更新规则', textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  void _reveal(GlobalKey key, [FocusNode? focus]) =>
      _scroll.reveal(key, focus: focus);

  void _revealResult(GlobalKey key, [FocusNode? focus]) => _scroll.reveal(
    key,
    focus: focus,
    trailing: focus == _answerFocus && _reviewing ? _operationAreaKey : null,
    expectedInteraction: _busy ? _requestInteraction : null,
  );

  void _retainOperation(DiySkillScrollAnchor? anchor) => _scroll.retain(
    _reviewing,
    anchor,
    expectedInteraction: _busy ? _requestInteraction : _scroll.interaction,
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    int lines = 1,
    String? counter,
    String? hint,
    bool showLabel = true,
    bool embedded = false,
    bool readOnly = false,
    FocusNode? focus,
    Key? key,
  }) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(13)),
      borderSide: BorderSide(color: Color(0xFFE1E8F1)),
    );
    final input = TextField(
      key: key,
      controller: controller,
      focusNode: focus,
      readOnly: _fieldsLocked || readOnly,
      minLines: lines,
      maxLines: embedded ? null : (lines == 1 ? 1 : lines + 4),
      style: TextStyle(
        fontSize: 16,
        height: embedded ? 1.85 : 1.65,
        letterSpacing: 0,
        color: const Color(0xFF202936),
      ),
      onChanged: (_) => _onFieldChanged(controller),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF607087)),
        counterText: counter,
        filled: !embedded,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: embedded ? EdgeInsets.zero : const EdgeInsets.all(12),
        border: embedded ? InputBorder.none : border,
        enabledBorder: embedded ? InputBorder.none : border,
        focusedBorder: embedded
            ? InputBorder.none
            : border.copyWith(
                borderSide: const BorderSide(color: Color(0xFF0A84FF)),
              ),
      ),
    );
    if (!showLabel) return input;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 9,
      children: [
        ExcludeSemantics(child: Text(label, style: _diyFieldLabelStyle)),
        Semantics(label: label, child: input),
      ],
    );
  }
}

String _characterCount(String text, int limit) =>
    '${text.runes.length} / $limit';

const _diyReviewAccent = Color(0xFF0067D6);
const _diyReviewAccentSurface = Color(0xFFEDF5FF);

const _diyFieldLabelStyle = TextStyle(
  fontSize: 14,
  fontWeight: FontWeight.w600,
  color: Color(0xFF202936),
);
