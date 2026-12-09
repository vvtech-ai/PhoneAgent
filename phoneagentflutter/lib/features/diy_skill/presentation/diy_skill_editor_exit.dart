part of 'diy_skill_editor_page.dart';

extension _DiySkillEditorExit on _DiySkillEditorPageState {
  DiySkillSaveCheckpoint? _checkpointFrom(Map<String, dynamic> draft) =>
      DiySkillSaveCheckpoint.fromDraft(
        draft,
        nameLimit: _nameLimit,
        openingLimit: _openingLimit,
        fallbackOperation: _operation,
      );

  bool get _incompleteWork =>
      _hasQuestion ||
      _proposal != null ||
      _supplement.text.trim().isNotEmpty ||
      (_reviewing && _checkpointFrom(_snapshot()) == null);

  void _rememberSaveable() {
    if (!_reviewing || _incompleteWork) return;
    final checkpoint = _checkpointFrom(_snapshot());
    if (checkpoint != null) _saveCheckpoint = checkpoint;
  }

  Map<String, dynamic> _retainedDraft(DiySkillSaveCheckpoint? checkpoint) => {
    ..._snapshot(),
    if (checkpoint != null)
      ...checkpoint.toDraft()
    else ...{
      'reviewing': false,
      'name': '',
      'rules': '',
      'opening': '',
      'syncedRules': '',
      'automatic': true,
    },
    'question': '',
    'answer': '',
    'refineQuestion': null,
    'clarifications': <Map<String, String>>[],
    'proposal': null,
    'suggestion': null,
    'supplement': '',
    'lastSaveable': checkpoint?.toDraft(),
  };

  void _invalidatePendingRequest() {
    _revision++;
    _requestEpoch++;
    _busy = false;
    _refining = false;
    _ruleUpdatePending = false;
  }

  Future<void> _saveExitVersion(
    Map<String, dynamic> draft,
    DiySkillSaveCheckpoint? checkpoint,
  ) => _withRequest((revision) async {
    if (widget.skill == null) {
      try {
        await _storage.write(key: widget.draftKey, value: jsonEncode(draft));
        if (_current(revision)) _close(false);
      } catch (_) {
        if (mounted && _current(revision)) {
          showNativeNotice(context, '草稿保存失败，请重试');
        }
      }
      return;
    }
    if (checkpoint == null) {
      showNativeNotice(context, '尚无可保存的完整版本，请继续编辑');
      return;
    }
    await widget.repository.save(
      base: widget.skill,
      name: checkpoint.name,
      rules: checkpoint.rules,
      opening: checkpoint.opening,
      automaticOpening: checkpoint.automaticOpening,
      operation: checkpoint.operation,
    );
    if (!_current(revision)) return;
    try {
      await _storage.delete(key: widget.draftKey);
    } catch (_) {
      // The version has already been accepted by the server.
    }
    if (_current(revision)) _close(true);
  }, saving: true);

  Future<void> _exit() async {
    if (_leaving ||
        _saving ||
        _exitInProgress ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _dismissKeyboard();
    if (!_hasUnsavedEdits && !_busy) {
      _close(false);
      return;
    }
    _rememberSaveable();
    final checkpoint = _saveCheckpoint;
    final retained = _retainedDraft(checkpoint);
    final creating = widget.skill == null;
    final incomplete = _incompleteWork || _busy;
    final message = incomplete
        ? checkpoint == null
              ? '本轮生成尚未完成，将保留需求描述草稿。'
              : '本轮修改尚未完成，将保留上一次完整版本。'
        : creating
        ? '可以下次继续编辑。'
        : '保存后，新任务将使用更新后的规则。';

    _exitInProgress = true;
    try {
      final keep = await showDialog<bool>(
        context: context,
        builder: (dialog) {
          final display = DouLayoutScope.dataOf(dialog);
          return NativeBusinessDialog(
            title: creating ? '保留编辑草稿？' : '保存修改？',
            // Use the same iOS heavy-glyph workaround as NativeDetailHeader.
            titleStyle: creating && display.enabled && display.outerDisplay
                ? const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontVariations: [FontVariation('wght', 800)],
                  )
                : null,
            message: message,
            confirmLabel: creating ? '保留草稿' : '保存修改',
            dismissLabel: '放弃修改',
            onConfirm: () => Navigator.pop(dialog, true),
            onDismiss: () => Navigator.pop(dialog, false),
            onClose: () => Navigator.pop(dialog),
          );
        },
      );
      if (keep == null ||
          !mounted ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _cancelPendingRequestForExit();
      if (!keep) {
        _close(false);
      } else {
        await _saveExitVersion(retained, checkpoint);
      }
    } finally {
      _exitInProgress = false;
    }
  }
}
