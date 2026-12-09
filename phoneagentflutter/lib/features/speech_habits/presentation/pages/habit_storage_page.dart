import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/dou/dou_modal_region.dart';
import '../../../../core/design/native_confirmation_dialog.dart';
import '../../domain/habit_storage.dart';
import '../controller/habit_controller.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_surface.dart';

class HabitStoragePage extends ConsumerStatefulWidget {
  const HabitStoragePage({super.key});

  @override
  ConsumerState<HabitStoragePage> createState() => _HabitStoragePageState();
}

class _HabitStoragePageState extends ConsumerState<HabitStoragePage> {
  static const _options = {0: '永久', 7: '7 天', 30: '30 天', -1: '自定义'};
  late final HabitController controller;
  final daysInput = TextEditingController();
  final daysFocus = FocusNode();
  HabitStorageOverview? overview;
  int? selection;
  bool editingCustom = false;
  bool busy = true;
  String? status;

  @override
  void initState() {
    super.initState();
    controller = ref.read(habitControllerProvider.notifier);
    _loadOnEntry();
  }

  @override
  void dispose() {
    daysInput.dispose();
    daysFocus.dispose();
    super.dispose();
  }

  bool get isCurrent =>
      mounted &&
      identical(controller, ref.read(habitControllerProvider.notifier));

  Future<void> _loadOnEntry() async {
    await controller.checkExpired();
    if (isCurrent) await _reload();
  }

  Future<void> _reload({
    String? feedback,
    bool preserveSelection = false,
  }) async {
    try {
      final result = await controller.storageOverview();
      if (!isCurrent) return;
      setState(() {
        overview = result;
        if (!preserveSelection) {
          selection = _options.containsKey(result.days) ? result.days : -1;
          daysInput.text = selection == -1 ? '${result.days}' : '';
          editingCustom = false;
        }
        status = feedback;
        busy = false;
      });
    } on Object {
      if (!isCurrent) return;
      setState(() {
        overview = null;
        status = feedback ?? '读取失败，请返回后重试';
        busy = false;
      });
    }
  }

  void _choose(int? days) {
    if (busy || overview == null) return;
    if (days == null && selection == -1) days = -1;
    if (days == null) return;
    setState(() {
      selection = days;
      editingCustom = days == -1;
    });
    if (days == -1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isCurrent && selection == -1 && !busy) daysFocus.requestFocus();
      });
    } else {
      _confirm(days: days);
    }
  }

  void _submitCustom() {
    final days = int.tryParse(daysInput.text);
    if (days != null && days >= 1 && days <= 3650) _confirm(days: days);
  }

  Future<void> _confirm({int? days}) async {
    final snapshot = overview;
    if (busy ||
        snapshot == null ||
        (days == null && snapshot.clearable.isEmpty)) {
      return;
    }
    final clearing = days == null;
    daysFocus.unfocus();
    setState(() {
      busy = true;
      status = null;
    });
    final confirmed = await showDouGeneralDialog<bool>(
      context: context,
      pageBuilder: (_, _, _) => NativeConfirmationDialog(
        title: clearing ? '清理已学习的原声？' : '更改原声保留时长？',
        message: clearing
            ? '将清理当前账号在本机可释放的 ${_size(snapshot.clearableBytes)}。清理后无法再播放这些原声。'
            : '新期限适用于已有录音。到期且已完成学习的原声会被清理。',
        confirmLabel: '确认',
        danger: clearing,
      ),
    );
    if (!isCurrent) return;
    if (confirmed != true) {
      setState(() {
        selection = _options.containsKey(snapshot.days) ? snapshot.days : -1;
        daysInput.text = selection == -1 ? '${snapshot.days}' : '';
        editingCustom = false;
        busy = false;
      });
      return;
    }
    var feedback = '操作失败，请重试';
    try {
      final result = clearing
          ? await controller.clearLearned(snapshot)
          : await controller.setRetentionDays(days);
      if (!result.incomplete) {
        feedback = clearing ? '已释放 ${_size(result.releasedBytes)}' : '保留时长已更新';
      }
    } on Object {
      // Re-read the persisted setting and actual bytes, including partial releases.
    }
    if (isCurrent) await _reload(feedback: feedback);
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(habitControllerProvider.notifier);
    if (!identical(current, controller)) {
      return const HabitSurface(title: '录音管理', children: []);
    }
    ref.listen(
      habitControllerProvider.select(
        (state) => state.value?.recordings
            .where((recording) => recording.originalBytes > 0)
            .map(
              (recording) => [
                recording.id,
                recording.originalBytes,
                recording.status,
                for (final clip in recording.clips) ...[
                  clip.id,
                  clip.version,
                  clip.learningStatus,
                ],
              ].join(':'),
            )
            .join('|'),
      ),
      (previous, next) {
        if (!busy && previous != null && next != null && previous != next) {
          setState(() => busy = true);
          _reload(feedback: status, preserveSelection: true);
        }
      },
    );
    final storage = overview;
    final canSave = switch (int.tryParse(daysInput.text)) {
      final int days => days >= 1 && days <= 3650,
      _ => false,
    };
    return HabitSurface(
      title: '录音管理',
      children: [
        HabitCard(
          child: Text(
            storage == null
                ? (busy ? '正在统计本机原声…' : '读取失败，请返回后重试')
                : '本机原声 ${_size(storage.totalBytes)} · 可清理 ${_size(storage.clearableBytes)}',
          ),
        ),
        const HabitSectionLabel('原声保留时长'),
        const Text(
          '按录音日期计算。清理后保留转写、联系人和已学到的习惯。待整理或待学习的原声继续保留。',
          style: TextStyle(color: habitMuted, fontSize: 14),
        ),
        const SizedBox(height: 10),
        HabitCard(
          padding: 0,
          child: RadioGroup<int>(
            groupValue: selection,
            onChanged: _choose,
            child: Column(
              children: [
                for (final entry in _options.entries) ...[
                  if (entry.key != 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  RadioListTile<int>(
                    value: entry.key,
                    title: Text(entry.value),
                    subtitle:
                        entry.key == -1 &&
                            selection == -1 &&
                            !editingCustom &&
                            storage != null
                        ? Text('${storage.days} 天')
                        : null,
                    toggleable: entry.key == -1,
                    controlAffinity: ListTileControlAffinity.trailing,
                    activeColor: habitBlue,
                    enabled: !busy && storage != null,
                  ),
                ],
                if (selection == -1 && editingCustom)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Flexible(
                          child: Semantics(
                            label: '自定义天数',
                            child: TextField(
                              controller: daysInput,
                              focusNode: daysFocus,
                              enabled: !busy,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              onChanged: (_) => setState(() {}),
                              onSubmitted: (_) => _submitCustom(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text('天'),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: busy || !canSave ? null : _submitCustom,
                          child: const Text('保存'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const HabitSectionLabel('释放空间'),
        HabitCard(
          padding: 0,
          child: TextButton(
            onPressed: busy || storage == null || storage.clearable.isEmpty
                ? null
                : () => _confirm(),
            style: TextButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              foregroundColor: const Color(0xffb52f3f),
              minimumSize: const Size.fromHeight(50),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            child: const Text('清理已学习的原声'),
          ),
        ),
        if (status != null && (storage != null || status != '读取失败，请返回后重试'))
          HabitTransientNotice(
            key: ValueKey(status),
            message: status!,
            padding: const EdgeInsets.only(top: 8),
          ),
      ],
    );
  }

  static String _size(int bytes) => bytes < 1048576
      ? '${(bytes / 1024).toStringAsFixed(0)} KB'
      : '${(bytes / 1048576).toStringAsFixed(1)} MB';
}
