import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/dou/dou_action_surface.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/dou/dou_page_layout.dart';
import '../../../../core/design/native_header_save_button.dart';
import '../../data/habit_preview_cache.dart';
import '../../data/server_habit_repository.dart';
import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import '../controller/habit_playback_controller.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_surface.dart';
import '../widgets/habit_server_tone_preview.dart';
import '../widgets/habit_tone_preview.dart';

class HabitProfileEditPage extends ConsumerStatefulWidget {
  const HabitProfileEditPage({
    super.key,
    required this.contact,
    required this.traits,
    required this.tones,
    this.example,
    this.playExample,
  });

  final HabitContact contact;
  final List<String> traits;
  final List<HabitToneTag> tones;
  final String? example;
  final VoidCallback? Function(WidgetRef, HabitPlaybackController)? playExample;

  @override
  ConsumerState<HabitProfileEditPage> createState() =>
      _HabitProfileEditPageState();
}

class _HabitProfileEditPageState extends ConsumerState<HabitProfileEditPage> {
  late final String owner;
  late final repository = ref.read(habitRepositoryProvider);
  late final HabitPlaybackController playback;
  late final phone = TextEditingController(text: widget.contact.phone);
  late final name = TextEditingController(text: widget.contact.name);
  late final traits = [
    for (var i = 0; i < habitFields.length; i++)
      TextEditingController(
        text: i < widget.traits.length ? widget.traits[i] : '',
      ),
  ];
  late final tones = [
    for (final tone in widget.tones) _ToneDraft(tone.name, tone.description),
  ];
  final _draftPreviewCache = HabitPreviewCache();
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    owner = ref.read(habitOwnerProvider);
    playback = HabitPlaybackController(owner);
  }

  @override
  void dispose() {
    _draftPreviewCache.clear();
    playback.dispose();
    phone.dispose();
    name.dispose();
    for (final field in traits) {
      field.dispose();
    }
    super.dispose();
  }

  List<HabitToneTag> _savedTones() => [
    for (final tone in tones)
      if (tone.name.trim().isNotEmpty)
        HabitToneTag(tone.name.trim(), tone.description.trim()),
  ];

  String _previewInput(List<HabitToneTag> tags) => jsonEncode([
    for (final tag in tags) [tag.name, tag.description],
  ]);

  void _changeTones(VoidCallback change) {
    final previous = _previewInput(_savedTones());
    change();
    if (_previewInput(_savedTones()) != previous) _draftPreviewCache.clear();
  }

  Future<void> _save() async {
    if (saving || !identical(repository, ref.read(habitRepositoryProvider))) {
      return;
    }
    final updated = HabitContact.parse(name.text, phone.text);
    if (updated == null) {
      setState(() => error = '请填写称呼和有效的电话号码');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final edits = traits.map((input) => input.text.trim()).toList();
      final tags = _savedTones();
      final result = await ref
          .read(habitControllerProvider.notifier)
          .edit(
            widget.contact,
            updated,
            edits,
            tags,
            changedTraits: {
              for (final (i, text) in edits.indexed)
                if (text !=
                    (i < widget.traits.length ? widget.traits[i].trim() : ''))
                  i,
            },
            updateToneTags:
                tags.length != widget.tones.length ||
                tags.indexed.any(
                  (entry) =>
                      entry.$2.name != widget.tones[entry.$1].name.trim() ||
                      entry.$2.description !=
                          widget.tones[entry.$1].description.trim(),
                ),
          );
      if (!mounted ||
          !identical(repository, ref.read(habitRepositoryProvider))) {
        return;
      }
      switch (result) {
        case HabitProfileSave.saved:
          _draftPreviewCache.clear();
          Navigator.pop(context, updated);
        case HabitProfileSave.duplicateNumber:
          setState(() => error = '这个号码已有说话习惯');
        case HabitProfileSave.unavailable:
          setState(() => error = '录音已更新，请返回后重试');
      }
    } catch (_) {
      if (mounted) setState(() => error = '保存失败，请重试');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _preview() async {
    final tags = _savedTones();
    if (tags.isEmpty) {
      habitNotice(context, '先填写一个语气标签');
      return;
    }
    FocusScope.of(context).unfocus();
    final current = repository;
    if (current is ServerHabitRepository) {
      final input = _previewInput(tags);
      bool isCurrent() =>
          mounted &&
          ModalRoute.of(context)?.isActive == true &&
          owner == ref.read(habitOwnerProvider) &&
          identical(current, ref.read(habitRepositoryProvider));

      await showHabitServerTonePreview(
        context,
        playback,
        (voice, refreshFrom, sheetIsCurrent) {
          final assetVersion = voice.version!;
          bool draftCurrent() =>
              sheetIsCurrent() && _previewInput(_savedTones()) == input;
          return _draftPreviewCache.load(
            (
              phone: widget.contact.phone,
              profile: input,
              model: voice.model,
              voice: assetVersion,
              mode: voice.type!.name,
            ),
            refreshFrom: refreshFrom,
            isCurrent: draftCurrent,
            generate: () => HabitPreview.request(
              () => current.api.preview(
                widget.contact.phone,
                tags,
                assetVersion: assetVersion,
              ),
              refreshFrom: refreshFrom,
              isCurrent: draftCurrent,
            ),
          );
        },
        example: widget.example,
        playExample: (ref) => widget.playExample?.call(ref, playback),
        isCurrent: isCurrent,
      );
    } else {
      await showHabitTonePreview(context, playback, tags);
    }
    if (mounted) await playback.stop();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(habitRepositoryProvider, (_, next) {
      if (!identical(repository, next)) {
        _draftPreviewCache.clear();
        playback.stop();
      }
    });
    ref.listen(habitOwnerProvider, (previous, next) {
      if (previous != next) {
        _draftPreviewCache.clear();
        playback.stop();
      }
    });
    final sameOwner =
        owner == ref.watch(habitOwnerProvider) &&
        identical(repository, ref.watch(habitRepositoryProvider));
    final isDuo = DouLayoutScope.dataOf(context).enabled;
    final VoidCallback? onCancel = saving
        ? null
        : () {
            if (context.mounted && ModalRoute.isCurrentOf(context) != false) {
              Navigator.pop(context);
            }
          };
    final onSave = saving || !sameOwner ? null : _save;
    final saveLabel = saving ? '正在保存…' : '保存';
    final close = DouRailBackButton(
      label: '取消',
      icon: Icons.close,
      onPressed: onCancel,
    );

    Widget header(bool cancelInRail) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          if (!cancelInRail)
            if (isDuo)
              close
            else
              TextButton(
                onPressed: onCancel,
                style: TextButton.styleFrom(foregroundColor: habitMuted),
                child: const Text('取消'),
              ),
          if (isDuo) const SizedBox(width: 8),
          const Expanded(
            child: Text(
              '改说话习惯',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          if (isDuo)
            NativeHeaderSaveButton(onPressed: onSave, label: saveLabel)
          else
            TextButton(
              onPressed: onSave,
              style: TextButton.styleFrom(foregroundColor: habitBlue),
              child: Text(saveLabel),
            ),
        ],
      ),
    );

    return HabitSurface(
      title: '改说话习惯',
      header: isDuo
          ? DouPageActions(actions: [close], builder: header)
          : header(false),
      children: sameOwner
          ? [
              if (error case final message?)
                Text(message, style: const TextStyle(color: Colors.red)),
              _field('电话号码', phone, keyboard: TextInputType.phone, top: 7),
              _field('称呼', name),
              for (var i = 0; i < traits.length; i++)
                _field(habitFields[i], traits[i], lines: 2),
              _label('语气标签', bottom: 2),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  '电话里跟他说话会用这些语气，也会用意思相近的',
                  style: TextStyle(color: habitMuted, fontSize: 12),
                ),
              ),
              for (final tone in tones)
                Padding(
                  key: ObjectKey(tone),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HabitCard(
                    padding: 0,
                    child: Column(
                      children: [
                        TextFormField(
                          initialValue: tone.name,
                          onChanged: (value) =>
                              _changeTones(() => tone.name = value),
                          enabled: !saving,
                          decoration: _input.copyWith(
                            hintText: '语气',
                            suffixIcon: IconButton(
                              tooltip: '删除语气标签',
                              onPressed: saving
                                  ? null
                                  : () => setState(
                                      () => _changeTones(
                                        () => tones.remove(tone),
                                      ),
                                    ),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: habitMuted,
                              ),
                            ),
                          ),
                        ),
                        const Divider(height: 1, indent: 14, endIndent: 14),
                        TextFormField(
                          initialValue: tone.description,
                          onChanged: (value) =>
                              _changeTones(() => tone.description = value),
                          enabled: !saving,
                          decoration: _input.copyWith(hintText: '什么时候会用这种语气'),
                        ),
                      ],
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: saving
                      ? null
                      : () => setState(() => tones.add(_ToneDraft('', ''))),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('加一个语气'),
                  style: TextButton.styleFrom(foregroundColor: habitBlue),
                ),
              ),
              TextButton.icon(
                onPressed: saving || tones.isEmpty ? null : _preview,
                icon: const Icon(Icons.volume_up_outlined, size: 18),
                label: const Text('按这几个试听'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  foregroundColor: habitBlue,
                  backgroundColor: const Color(0xffe7f0fc),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ]
          : const [Text('账号已切换')],
    );
  }

  Widget _field(
    String label,
    TextEditingController input, {
    TextInputType? keyboard,
    int lines = 1,
    double top = 24,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(label, top: top),
      HabitCard(
        padding: 0,
        child: TextField(
          key: ValueKey(label),
          controller: input,
          enabled: !saving,
          maxLines: lines,
          keyboardType: keyboard,
          style: const TextStyle(fontSize: 14, height: 1.4),
          decoration: _input,
        ),
      ),
    ],
  );

  Widget _label(String label, {double top = 24, double bottom = 7}) => Padding(
    padding: EdgeInsets.only(left: 4, top: top, bottom: bottom),
    child: Text(label, style: const TextStyle(color: habitMuted, fontSize: 14)),
  );

  static const _input = InputDecoration(
    isDense: true,
    border: InputBorder.none,
    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  );
}

class _ToneDraft {
  _ToneDraft(this.name, this.description);

  String name, description;
}
