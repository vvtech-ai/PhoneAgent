import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/safe_bottom_list_view.dart';
import '../../../app/app_providers.dart';
import '../../../app/business_providers.dart';
import '../../../app/diy_skill_providers.dart';
import '../../home/presentation/controller/diy_home_card_controller.dart';
import '../../../core/design/native_business_dialog.dart';
import '../../../core/design/native_confirmation_dialog.dart';
import '../../../core/design/native_gradient_action.dart';
import '../../../core/design/native_notice.dart';
import '../../../core/design/native_page_background.dart';
import '../../../core/design/native_page_header.dart';
import '../../auth/presentation/controller/auth_providers.dart';
import '../data/diy_skill_draft_storage.dart';
import '../data/diy_skill_repository.dart';
import 'diy_skill_dialog_option.dart';
import 'diy_skill_editor_page.dart';
import 'diy_skill_footer.dart';
import 'diy_skill_library_card.dart';

typedef _SavedDraft = ({DiySkill? skill, String key, String contents});

class DiySkillLibraryPage extends ConsumerStatefulWidget {
  const DiySkillLibraryPage({required this.ownerEpoch, super.key});

  final int? ownerEpoch;

  @override
  ConsumerState<DiySkillLibraryPage> createState() =>
      _DiySkillLibraryPageState();
}

class _DiySkillLibraryPageState extends ConsumerState<DiySkillLibraryPage> {
  bool _busy = false;
  Future<bool>? _hasNewDraft;

  @override
  void initState() {
    super.initState();
    _refreshDraft();
  }

  String? _draftKey(DiySkill? skill) {
    final credentials = ref
        .read(sessionControllerProvider.notifier)
        .credentials;
    if (credentials == null) return null;
    final config = ref.read(appConfigProvider);
    final scope = sha256.convert(
      utf8.encode('${config.environment}:${credentials.accountId}'),
    );
    return 'diy_skill_draft.$scope.${skill?.id ?? "new"}';
  }

  void _refreshDraft() {
    final key = _draftKey(null);
    if (key != null) _hasNewDraft = _draftExists(key);
  }

  Future<bool> _draftExists(String key) async {
    try {
      return await _readDraft(key, null) != null;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _readDraft(String key, int? version) async {
    final raw = await diySkillDraftStorage.read(key: key);
    if (raw == null) return null;
    try {
      final draft = jsonDecode(raw);
      return draft is Map && draft['version'] == version ? raw : null;
    } on FormatException {
      return null;
    }
  }

  bool get _ownsRoute =>
      mounted && ref.read(loginEpochProvider) == widget.ownerEpoch;

  bool get _isCurrent =>
      _ownsRoute && ModalRoute.of(context)?.isCurrent == true;

  Future<_SavedDraft?> _findDraft(
    DiySkill selected,
    List<DiySkill> skills,
  ) async {
    for (final skill in [
      selected,
      null,
      ...skills.where((skill) => skill.id != selected.id),
    ]) {
      if (!_isCurrent) return null;
      final key = _draftKey(skill);
      if (key == null) return null;
      final contents = await _readDraft(key, skill?.version);
      if (contents != null) return (skill: skill, key: key, contents: contents);
    }
    return null;
  }

  Future<void> _editSkill(DiySkill selected, List<DiySkill> skills) async {
    if (!_isCurrent || _busy) return;
    setState(() => _busy = true);
    DiySkill? target = selected;
    var resumeDraft = false;
    try {
      final draft = await _findDraft(selected, skills);
      if (!mounted || !_isCurrent) return;
      if (draft != null) {
        if (draft.skill?.id != selected.id) {
          final resume = await showDialog<bool>(
            context: context,
            builder: (dialog) => NativeBusinessDialog(
              title: '先处理未保存的草稿',
              message: '继续编辑并保存，或放弃草稿后再编辑其他 Skill。',
              confirmLabel: '继续编辑',
              dismissLabel: '放弃草稿',
              onClose: () => Navigator.pop(dialog),
              onConfirm: () => Navigator.pop(dialog, true),
              onDismiss: () => Navigator.pop(dialog, false),
            ),
          );
          if (!_isCurrent || resume == null) return;
          if (!resume) {
            await _discardSavedDraft(draft);
            return;
          }
        }
        target = draft.skill;
        resumeDraft = true;
      }
    } catch (_) {
      if (mounted && _isCurrent) showNativeNotice(context, '草稿暂时无法处理，请重试');
      return;
    } finally {
      if (_ownsRoute) setState(() => _busy = false);
    }
    await _edit(skill: target, resumeDraft: resumeDraft);
  }

  Future<void> _discardSavedDraft(_SavedDraft draft) async {
    const storage = diySkillDraftStorage;
    final current = await storage.read(key: draft.key);
    if (!mounted || !_isCurrent) return;
    if (current == draft.contents) {
      await storage.delete(key: draft.key);
    } else if (current != null) {
      showNativeNotice(context, '草稿已变更，请重试');
    }
    if (_ownsRoute) setState(_refreshDraft);
  }

  Future<void> _edit({DiySkill? skill, bool resumeDraft = false}) async {
    if (!_isCurrent || _busy) return;
    final key = _draftKey(skill);
    if (key == null) return;
    final repository = ref.read(diySkillRepositoryProvider);
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DiySkillEditorPage(
          repository: repository,
          draftKey: key,
          skill: skill,
          resumeDraft: resumeDraft,
        ),
      ),
    );
    if (!_ownsRoute) return;
    setState(_refreshDraft);
    if (saved == true) ref.invalidate(diySkillsProvider);
  }

  Future<void> _manage(DiySkill skill) async {
    if (!_ownsRoute || _busy || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final remove = await showDialog<bool>(
      context: context,
      barrierColor: diySkillDialogBarrier,
      builder: (dialog) => NativeBusinessDialog(
        title: '管理 Skill',
        optionList: true,
        confirmLabel: '',
        onConfirm: null,
        onClose: () => Navigator.pop(dialog),
        actions: DiySkillDialogOption(
          title: '删除 Skill',
          description: '已创建的任务和历史记录保留',
          onPressed: () => Navigator.pop(dialog, true),
        ),
      ),
    );
    if (remove == true && _ownsRoute) await _update(skill, delete: true);
  }

  Future<void> _update(DiySkill skill, {bool delete = false}) async {
    if (!_ownsRoute || _busy) return;
    setState(() => _busy = true);
    try {
      if (delete) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => NativeConfirmationDialog(
            title: '删除 Skill？',
            message: '删除「${skill.name}」后，将从技能库和首页移除。已发起的任务仍可查看。',
            confirmLabel: '删除',
            danger: true,
          ),
        );
        if (!_ownsRoute || confirmed != true) return;
        await ref.read(diySkillRepositoryProvider).delete(skill.id);
      } else {
        await ref
            .read(diyHomeCardControllerProvider)
            .setVisible(skill.id, !skill.showOnHome);
      }
      if (_ownsRoute) ref.invalidate(diySkillsProvider);
    } catch (error) {
      if (mounted && _ownsRoute) {
        ref.invalidate(diySkillsProvider);
        showNativeNotice(
          context,
          error is DiyHomeCardFailure ? error.message : '操作未完成，请重试',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(loginEpochProvider, (_, next) {
      if (next != widget.ownerEpoch) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
    if (ref.watch(loginEpochProvider) != widget.ownerEpoch) {
      return const SizedBox.shrink();
    }
    final catalog = ref.watch(diySkillsProvider);
    return NativePageBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        bottomNavigationBar: catalog.asData?.value == null
            ? null
            : DiySkillFooter(
                children: [
                  NativeGradientAction(
                    label: '＋ 创建 Skill',
                    onPressed: _busy ? null : _edit,
                  ),
                ],
              ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              NativePageHeader(
                title: 'DIY Skill',
                onBack: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: catalog.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(diySkillsProvider),
                      child: const Text('加载失败，点击重试'),
                    ),
                  ),
                  data: (skills) => skills == null
                      ? const Center(child: Text('DIY Skill 暂不可用'))
                      : SafeBottomListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            const Text(
                              '把常用做法，交给你的电话助手。',
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.65,
                                color: Color(0xFF607087),
                              ),
                            ),
                            const SizedBox(height: 18),
                            FutureBuilder<bool>(
                              future: _hasNewDraft,
                              builder: (context, snapshot) =>
                                  snapshot.data == true
                                  ? Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 16,
                                      ),
                                      child: NativeGradientAction(
                                        label: '继续编辑未保存的草稿',
                                        tone: NativeActionTone.secondary,
                                        backgroundColor: const Color(
                                          0xFFEDF5FF,
                                        ),
                                        foregroundColor: const Color(
                                          0xFF0067D6,
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : () => _edit(resumeDraft: true),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            if (skills.isEmpty)
                              const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text('还没有创建 Skill'),
                                ),
                              ),
                            for (final skill in skills)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: DiySkillLibraryCard(
                                  skill: skill,
                                  onMore: _busy ? null : () => _manage(skill),
                                  onHome: _busy ? null : () => _update(skill),
                                  onEdit: _busy
                                      ? null
                                      : () => _editSkill(skill, skills),
                                  onUse: _busy
                                      ? null
                                      : () =>
                                            Navigator.pop(context, skill.card),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
