import '../../../core/design/android_bundled_font.dart';

import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/design/ai_content_notice.dart';
import '../../../core/design/dou/dou_layout_scope.dart';
import '../../../core/design/native_business_dialog.dart';
import '../../../core/design/native_card_style.dart';
import '../../../core/design/native_gradient_action.dart';
import '../../../core/design/native_notice.dart';
import '../../../core/design/native_page_background.dart';
import '../../../core/design/native_page_header.dart';
import '../../../core/network/account_session.dart';
import '../../conversation/domain/conversation_ids.dart';
import '../data/diy_skill_draft_storage.dart';
import '../data/diy_skill_repository.dart';
import '../domain/diy_skill_rules.dart';
import '../domain/diy_skill_save_checkpoint.dart';
import 'diy_skill_dialog_option.dart';
import 'diy_skill_footer.dart';
import 'diy_skill_editor_scroll.dart';
import 'diy_skill_rules_text.dart';
import 'diy_skill_proposal_card.dart';

part 'diy_skill_editor_view.dart';
part 'diy_skill_editor_feedback.dart';
part 'diy_skill_editor_exit.dart';

const _descriptionLimit = 1000;
const _generationAnswerLimit = 2000;
const _nameLimit = 60;
const _openingLimit = diyOpeningLimit;
const _supplementLimit = 1000;

const _examples = [
  '帮我邀请客户了解楼盘，只安排线上看房。',
  '打电话通知同事开会，确认是否收到通知。',
  '帮我预约服务，确认可用时间和预约条件。',
  '帮我邀请候选人参加面试，确认是否有空。',
  '帮我做售后回访，记录问题，退款交给我确认。',
  '联系供货方，确认交货时间和数量。',
];

const _templates = {
  '销售沟通': (
    '请告诉我本次需要联系的客户和产品。',
    '确认客户、产品、沟通目标和授权。',
    '说明来意，介绍已确认的产品信息，记录意向。不承诺未经授权的价格。',
  ),
  '日常通知': ('请告诉我本次要通知谁、通知什么。', '确认名单、通知内容和时间。', '说明来意，转达通知，确认是否收到并记录答复。'),
  '预约服务': (
    '请告诉我想预约的服务和时间。',
    '确认联系对象、服务、时间及限制。',
    '询问是否可预约，记录对方确认的条件；需用户决定时如实反馈。',
  ),
};

class DiySkillEditorPage extends StatefulWidget {
  const DiySkillEditorPage({
    required this.repository,
    required this.draftKey,
    this.skill,
    this.resumeDraft = false,
    this.initialUnsavedDraft,
    this.storage = diySkillDraftStorage,
    super.key,
  });

  final DiySkillRepository repository;
  final String draftKey;
  final DiySkill? skill;
  final bool resumeDraft;
  final Map<String, dynamic>? initialUnsavedDraft;
  final FlutterSecureStorage storage;

  @override
  State<DiySkillEditorPage> createState() => _DiySkillEditorPageState();
}

class _DiySkillEditorPageState extends State<DiySkillEditorPage> {
  final _description = TextEditingController(text: _examples.first);
  final _answer = TextEditingController();
  final _name = TextEditingController();
  final _rules = TextEditingController();
  final _opening = TextEditingController();
  final _supplement = TextEditingController();
  FlutterSecureStorage get _storage => widget.storage;
  final _rulesFocus = FocusNode();
  final _supplementFocus = FocusNode();
  final _answerFocus = FocusNode();
  final _rulesFieldKey = GlobalKey();
  final _supplementFieldKey = GlobalKey();
  final _reviewStatusKey = GlobalKey();
  final _openingFieldKey = GlobalKey();
  final _operationAreaKey = GlobalKey();
  final _scroll = DiySkillEditorScroll();
  int _requestInteraction = 0;
  final _refineQuestionKey = GlobalKey();
  final _generateQuestionKey = GlobalKey();
  final _saveErrorKey = GlobalKey();
  final _proposalKey = GlobalKey();
  bool _reviewing = false;
  bool _restoredDescriptionEditable = false;
  bool _editingRules = false;
  String _reviewStatus = '';
  bool _unappliedSupplement = false;
  int _revision = 0, _example = 0;
  int _requestEpoch = 0;
  DiySkillSaveCheckpoint? _saveCheckpoint;
  bool _busy = false, _automatic = true, _leaving = false;
  bool _saving = false;
  bool _exitInProgress = false;
  bool _refining = false;
  bool _ruleUpdatePending = false;
  String _question = '', _operation = newConversationId();
  String? _refineQuestion;
  List<Map<String, String>> _clarifications = const [];
  Map<String, dynamic>? _undo;
  Map<String, String>? _proposal;
  late Map<String, dynamic> _exitBaseline;

  @override
  void initState() {
    super.initState();
    final skill = widget.skill;
    if (skill != null) {
      _reviewing = true;
      _name.text = skill.name;
      _rules.text = skill.rules;
      _opening.text = skill.opening;
      _automatic = skill.automaticOpening;
    }
    _rememberSaveable();
    _exitBaseline = _snapshot();
    final draft = widget.initialUnsavedDraft;
    if (draft == null) {
      _restoreDraft();
    } else {
      _apply(draft);
      _rememberSaveable();
    }
  }

  @override
  void dispose() {
    _description.dispose();
    _answer.dispose();
    _name.dispose();
    _rules.dispose();
    _opening.dispose();
    _supplement.dispose();
    _rulesFocus.dispose();
    _supplementFocus.dispose();
    _answerFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    try {
      final raw = await _storage.read(key: widget.draftKey);
      if (!mounted || _leaving || raw == null || _revision != 0) return;
      final draft = jsonDecode(raw) as Map<String, dynamic>;
      if (draft['version'] != widget.skill?.version) return;
      final resume = widget.resumeDraft
          ? true
          : await showDialog<bool>(
              context: context,
              builder: (dialog) => NativeBusinessDialog(
                title: '继续编辑草稿？',
                confirmLabel: '继续编辑',
                dismissLabel: '重新创建',
                onConfirm: () => Navigator.pop(dialog, true),
                onDismiss: () => Navigator.pop(dialog, false),
              ),
            );
      if (!mounted || _leaving || _revision != 0) return;
      if (resume == true) {
        setState(() {
          _apply(draft);
          _exitBaseline = _snapshot();
        });
      }
      if (resume == false) await _storage.delete(key: widget.draftKey);
    } catch (_) {
      if (mounted) showNativeNotice(context, '草稿暂时无法读取');
    }
  }

  Map<String, dynamic> _snapshot() => {
    'version': widget.skill?.version,
    'reviewing': _reviewing,
    'description': _description.text,
    'answer': _answer.text,
    'question': _question,
    'refineQuestion': _refineQuestion,
    'clarifications': _clarifications,
    'name': _name.text,
    'rules': _rules.text,
    'opening': _opening.text,
    'supplement': _supplement.text,
    'automatic': _automatic,
    'operation': _operation,
    'proposal': _proposal,
    'lastSaveable': _saveCheckpoint?.toDraft(),
  };

  bool get _hasUnsavedEdits {
    final current = _snapshot();
    return const [
          'reviewing',
          'description',
          'answer',
          'question',
          'refineQuestion',
          'name',
          'rules',
          'opening',
          'supplement',
        ].any((field) => current[field] != _exitBaseline[field]) ||
        jsonEncode(current['clarifications']) !=
            jsonEncode(_exitBaseline['clarifications']) ||
        jsonEncode(current['proposal']) !=
            jsonEncode(_exitBaseline['proposal']);
  }

  void _apply(Map<String, dynamic> draft) {
    _description.text = draft['description'] as String? ?? _examples.first;
    _answer.text = draft['answer'] as String? ?? '';
    _question = draft['question'] as String? ?? '';
    _name.text = draft['name'] as String? ?? '';
    _rules.text = draft['rules'] as String? ?? '';
    _opening.text = draft['opening'] as String? ?? '';
    _reviewing =
        widget.skill != null ||
        ((draft['reviewing'] as bool?) ?? _rules.text.isNotEmpty);
    _restoredDescriptionEditable =
        !_reviewing &&
        _question.isNotEmpty &&
        _description.text.runes.length > _descriptionLimit;
    _editingRules = false;
    _reviewStatus = '';
    _refineQuestion = draft['refineQuestion'] as String?;
    _clarifications = [
      for (final turn in draft['clarifications'] as List? ?? const [])
        Map<String, String>.from(turn as Map),
    ];
    _unappliedSupplement = false;
    _supplement.text = draft['supplement'] as String? ?? '';
    _automatic = draft['automatic'] != false;
    // Legacy opening suggestions do not replace the user's current text.
    _operation = draft['operation'] as String? ?? newConversationId();
    _proposal = draft['proposal'] == null
        ? null
        : Map<String, String>.from(draft['proposal'] as Map);
    if (_proposal != null && _proposal!['baseRules'] != _normalizedRules) {
      _proposal = null;
    }
    if (draft.containsKey('lastSaveable')) {
      final saved = draft['lastSaveable'];
      _saveCheckpoint = saved is Map
          ? _checkpointFrom(Map<String, dynamic>.from(saved))
          : null;
    } else {
      // Old drafts have no separate checkpoint. Only a validated pair can
      // recover one; an existing Skill's initial version remains available.
      _saveCheckpoint = _checkpointFrom(draft) ?? _saveCheckpoint;
    }
  }

  void _changed({bool manual = true}) {
    _revision++;
    _operation = newConversationId();
    if (manual) _undo = null;
    _rememberSaveable();
  }

  String get _normalizedRules => normalizeDiyRules(_rules.text);

  bool get _fieldsLocked => _saving || _ruleUpdatePending;

  Future<void> _withRequest(
    Future<void> Function(int) run, {
    bool refining = false,
    bool saving = false,
  }) async {
    if (_busy || _leaving) return;
    final request = ++_requestEpoch;
    _rememberSaveable();
    _requestInteraction = _scroll.beginRequest();
    setState(() {
      _busy = true;
      _saving = saving;
      _refining = refining;
      _ruleUpdatePending = refining;
    });
    try {
      await run(_revision);
    } catch (error) {
      if (mounted && !_leaving && request == _requestEpoch) {
        showNativeNotice(
          context,
          error is DiySkillDraftFailure
              ? error.message
              : refining && error == ApiFailure.network
              ? '连接异常，已保留编辑内容，请重试'
              : '操作未完成，已保留编辑内容，请重试',
        );
      }
    } finally {
      if (mounted && request == _requestEpoch) {
        setState(() {
          _busy = false;
          _saving = false;
          _refining = false;
          _ruleUpdatePending = false;
        });
      }
    }
  }

  bool _current(int revision) => mounted && !_leaving && revision == _revision;

  void _cancelPendingRequestForExit() => setState(_invalidatePendingRequest);

  Future<bool> _confirm(
    String title,
    String message,
    String label, {
    String dismiss = '取消',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => NativeBusinessDialog(
          title: title,
          message: message,
          confirmLabel: label,
          dismissLabel: dismiss,
          onConfirm: () => Navigator.pop(dialog, true),
          onDismiss: () => Navigator.pop(dialog, false),
        ),
      ) ==
      true;

  Future<void> _nextExample() async {
    if (_description.text != _examples[_example] &&
        !await _confirm('替换当前描述？', '当前输入将替换为下一条示例。', '替换')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _example = (_example + 1) % _examples.length;
      _description.text = _examples[_example];
      _answer.clear();
      _question = '';
      _clarifications = const [];
      _changed();
    });
  }

  Future<void> _selectTemplate() async {
    final name = await showDialog<String>(
      context: context,
      barrierColor: diySkillDialogBarrier,
      builder: _buildTemplateDialog,
    );
    if (!mounted || name == null) return;
    _dismissKeyboard();
    _scroll.enterReview();
    final (opening, preparation, phone) = _templates[name]!;
    setState(() {
      _name.text = name;
      _reviewing = true;
      _reviewStatus = '模板已准备好，可以直接修改或补充要求。';
      _rules.text =
          '$diyPreparationHeading\n$preparation\n\n$diyCallHeading\n$phone';
      _opening.text = opening;
      _automatic = true;
      _clearClarification();
      _changed();
    });
  }

  Future<void> _generate() => _withRequest((revision) async {
    if (_description.text.runes.length > _descriptionLimit) {
      showNativeNotice(context, '需求描述最多 $_descriptionLimit 字');
      return;
    }
    if (_answer.text.runes.length > _generationAnswerLimit) {
      showNativeNotice(context, '澄清回答最多 $_generationAnswerLimit 字');
      return;
    }
    final turns = _submittedTurns(_question);
    final result = await widget.repository.draft('generate', {
      'description': _description.text,
      if (_answer.text.trim().isNotEmpty) 'clarification': _answer.text,
      if (turns.isNotEmpty) 'clarificationTurns': turns,
    });
    if (!mounted || !_current(revision)) return;
    switch (result['status']) {
      case 'NEEDS_CLARIFICATION':
        _askClarification(result['question'] as String, turns);
      case 'READY':
        final draft = result['draft'] as Map;
        _dismissKeyboard();
        _scroll.enterReview();
        setState(() {
          _undo = _snapshot();
          _name.text = draft['name'] as String;
          _reviewing = true;
          _reviewStatus = '规则已生成，你可以直接修改，也可以补充要求。';
          _rules.text = draft['rules'] as String;
          _opening.text = draft['opening'] as String;
          _automatic = true;
          _clearClarification();
          _changed(manual: false);
        });
      default:
        showNativeNotice(context, result['reason'] as String? ?? '暂时无法生成规则');
    }
  });

  Future<void> _refine() => _withRequest((revision) async {
    if (_proposal != null) return;
    if (_supplement.text.runes.length > _supplementLimit ||
        _answer.text.runes.length > _supplementLimit) {
      showNativeNotice(context, '单次补充限 $_supplementLimit 字');
      return;
    }
    if (!_validateRules()) return;
    _rulesFocus.unfocus();
    _supplementFocus.unfocus();
    _answerFocus.unfocus();
    final turns = _submittedTurns(_refineQuestion);
    final result = await widget.repository.draft('refine', {
      'rules': _normalizedRules,
      'supplement': _supplement.text,
      if (turns.isNotEmpty) 'clarificationTurns': turns,
    });
    if (!mounted || !_current(revision)) return;
    if (result['status'] == 'INVALID_MODEL_OUTPUT') {
      showNativeNotice(context, 'AI 未能整理规则，已保留编辑内容，请重试');
      return;
    }
    if (result['status'] == 'NEEDS_CLARIFICATION') {
      _askClarification(result['question'] as String, turns);
      return;
    }
    if (result['status'] == 'UNCHANGED') {
      final anchor = _scroll.capture(_operationAreaKey);
      setState(() {
        _reviewStatus = result['reason'] as String;
        _supplement.clear();
        _clearClarification();
        _unappliedSupplement = false;
        _changed(manual: false);
      });
      _retainOperation(anchor);
      return;
    }
    if (result['status'] != 'READY' && result['status'] != 'CONFLICT') {
      showNativeNotice(context, result['reason'] as String? ?? '暂时无法更新规则');
      return;
    }
    final draft = result['draft'] as Map;
    final candidate = {
      'rules': draft['rules'] as String,
      'baseRules': _normalizedRules,
      'reason': result['reason'] as String? ?? '',
    };
    if (result['status'] == 'CONFLICT') {
      setState(() {
        _proposal = candidate;
        _changed(manual: false);
      });
      _revealResult(_proposalKey);
      return;
    }
    _applyRefinement(candidate);
  }, refining: true);

  void _applyRefinement(Map<String, String> candidate, {bool adopted = false}) {
    final anchor = _scroll.capture(_operationAreaKey);
    setState(() {
      _undo = {..._snapshot(), 'proposal': null};
      _rules.text = candidate['rules']!;
      _proposal = null;
      _reviewStatus = adopted ? '已按你的选择更新规则。' : '已将补充内容整理到对应规则中。';
      _supplement.clear();
      _clearClarification();
      _unappliedSupplement = false;
      _changed(manual: false);
    });
    _retainOperation(anchor);
  }

  void _adoptProposal() {
    if (_busy || _proposal == null) return;
    if (_proposal!['baseRules'] != _normalizedRules) {
      setState(_invalidateProposal);
      return;
    }
    _applyRefinement(_proposal!, adopted: true);
  }

  void _rejectProposal() {
    if (_busy || _proposal == null) return;
    final anchor = _scroll.capture(_operationAreaKey);
    setState(() {
      _proposal = null;
      _supplement.clear();
      _clearClarification();
      _unappliedSupplement = false;
      _reviewStatus = '已保留原规则。';
      _changed(manual: false);
    });
    _retainOperation(anchor);
  }

  void _invalidateProposal() {
    _proposal = null;
    _reviewStatus = '规则已手动修改，请重新生成修改建议。';
    _changed();
  }

  Future<void> _save() => _withRequest((revision) async {
    if (_hasQuestion) {
      showNativeNotice(context, '请先回答补充问题并更新规则，再保存');
      _reveal(
        _reviewing ? _refineQuestionKey : _generateQuestionKey,
        _answerFocus,
      );
      return;
    }
    if (_proposal != null) {
      showNativeNotice(context, '请先选择保留原规则或按新要求修改，再保存');
      _reveal(_proposalKey);
      return;
    }
    if (_supplement.text.trim().isNotEmpty) {
      showNativeNotice(context, '请先更新规则，或清空补充描述后再保存');
      _dismissKeyboard();
      setState(() => _unappliedSupplement = true);
      _reveal(_saveErrorKey);
      return;
    }
    if (!_validateRules()) return;
    if (_name.text.trim().isEmpty || _name.text.runes.length > _nameLimit) {
      showNativeNotice(context, '请输入不超过 $_nameLimit 字的 Skill 名称');
      return;
    }
    if (!_validateOpening()) return;
    _rememberSaveable();
    await widget.repository.save(
      base: widget.skill,
      name: _name.text,
      rules: _normalizedRules,
      opening: _opening.text,
      automaticOpening: _automatic,
      operation: _operation,
    );
    if (!_current(revision)) return;
    try {
      await _storage.delete(key: widget.draftKey);
    } catch (_) {
      // The server has already committed the new version.
    }
    if (mounted) _close(true);
  }, saving: true);

  bool _validateOpening() {
    final error = diyOpeningError(_opening.text);
    if (error == null) return true;
    _reveal(_openingFieldKey);
    showNativeNotice(context, error);
    return false;
  }

  void _close(bool saved) {
    _dismissKeyboard();
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, saved);
      }
    });
  }

  bool _validateRules() {
    final error = diyRulesError(_rules.text);
    if (error == null) return true;
    if (!_editingRules) setState(() => _editingRules = true);
    showNativeNotice(context, error);
    _reveal(_rulesFieldKey);
    return false;
  }

  void _toggleRuleEditing() {
    if (_fieldsLocked) return;
    setState(() => _editingRules = !_editingRules);
    if (_editingRules) {
      _reveal(_rulesFieldKey, _rulesFocus);
    } else {
      _rulesFocus.unfocus();
    }
  }

  void _undoUpdate() {
    final returnsToReview = _undo!['reviewing'] == true;
    setState(() {
      _apply(_undo!);
      if (returnsToReview) _reviewStatus = '已恢复上次 AI 修改前的规则。';
      _changed();
    });
  }

  void _onFieldChanged(TextEditingController controller) => setState(() {
    _scroll.interacted();
    if (controller == _rules && _proposal != null) {
      _invalidateProposal();
      return;
    }
    if (controller == _opening) _automatic = false;
    if (controller == _supplement && controller.text.trim().isEmpty) {
      _unappliedSupplement = false;
    }
    _changed();
  });

  void _askClarification(String question, List<Map<String, String>> turns) {
    setState(() {
      _restoredDescriptionEditable = false;
      _clarifications = turns;
      _answer.clear();
      if (_reviewing) {
        _refineQuestion = question;
      } else {
        _question = question;
      }
      _changed(manual: false);
    });
    _revealResult(
      _reviewing ? _refineQuestionKey : _generateQuestionKey,
      _answerFocus,
    );
  }

  @override
  Widget build(BuildContext context) => _buildEditor(context);
}
