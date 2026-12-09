import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/business_providers.dart';
import '../../../../core/design/dou/dou_modal_region.dart';
import '../../../../core/widgets/route_provider_scope.dart';
import '../../../../core/network/account_session.dart';
import '../../../voice_clone/presentation/pages/clone_creation_route.dart';
import '../../../voice_clone/presentation/pages/professional_clone_route.dart';
import '../../data/api_habit_recordings.dart';
import '../../data/habit_preview_cache.dart';
import '../controller/habit_playback_controller.dart';
import '../controller/habit_providers.dart';
import 'habit_surface.dart';

Future<void> showHabitServerTonePreview(
  BuildContext context,
  HabitPlaybackController playback,
  Future<HabitPreview> Function(
    HabitPreviewEligibility voice,
    String? refreshFrom,
    bool Function() sheetIsCurrent,
  )
  fetch, {
  required bool Function() isCurrent,
  String? example,
  VoidCallback? Function(WidgetRef)? playExample,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  container.invalidate(habitToneVoiceProvider);
  var sheetOpen = true;
  bool sheetIsCurrent() => sheetOpen && isCurrent();
  final clone = await showDouModalBottomSheet<HabitPreviewEligibility>(
    context: context,
    isScrollControlled: true,
    coverOuterDisplayRail: true,
    builder: (_) => RouteProviderScope(
      container: container,
      child: _ServerPreview(
        playback: playback,
        fetch: (voice, refresh) => fetch(voice, refresh, sheetIsCurrent),
        isCurrent: sheetIsCurrent,
        example: example,
        playExample: playExample,
      ),
    ),
  );
  sheetOpen = false;
  await playback.stop();
  if (clone == null || !context.mounted || !isCurrent()) return;

  try {
    final catalog = await container.read(callModelRepositoryProvider).load();
    if (!context.mounted ||
        !isCurrent() ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final model = catalog.models
        .where(
          (model) =>
              model.available &&
              model.id == clone.model &&
              (clone.type == HabitCloneType.quick
                  ? model.supportsProfessionalVoiceClone
                  : model.supportsQuickVoiceClone ||
                        model.supportsProfessionalVoiceClone),
        )
        .firstOrNull;
    if (model == null) {
      habitNotice(context, '当前无法使用 Drama 3 克隆，请稍后重试。');
      return;
    }
    if (clone.type == HabitCloneType.quick) {
      await Navigator.of(context).push<ProfessionalCloneExit>(
        MaterialPageRoute(builder: (_) => ProfessionalCloneRoute(model: model)),
      );
    } else {
      await openCloneMethods(
        context,
        model: model,
        isCurrent: isCurrent,
        onModelStarted: (_) {},
        skipSingleMethodChooser: true,
      );
    }
  } catch (_) {
    if (context.mounted && isCurrent()) {
      habitNotice(context, '当前无法打开声音克隆，请稍后重试。');
    }
  }
}

class _ServerPreview extends ConsumerStatefulWidget {
  const _ServerPreview({
    required this.playback,
    required this.fetch,
    required this.isCurrent,
    this.example,
    this.playExample,
  });

  final HabitPlaybackController playback;
  final Future<HabitPreview> Function(
    HabitPreviewEligibility voice,
    String? refreshFrom,
  )
  fetch;
  final bool Function() isCurrent;
  final String? example;
  final VoidCallback? Function(WidgetRef)? playExample;

  @override
  ConsumerState<_ServerPreview> createState() => _ServerPreviewState();
}

class _ServerPreviewState extends ConsumerState<_ServerPreview> {
  bool _refreshedAfterConflict = false;

  void _refresh() {
    _refreshedAfterConflict = false;
    ref.invalidate(habitToneVoiceProvider);
  }

  void _assetChanged() {
    if (_refreshedAfterConflict || !widget.isCurrent()) return;
    _refreshedAfterConflict = true;
    ref.invalidate(habitToneVoiceProvider);
  }

  @override
  Widget build(BuildContext context) {
    final eligibility = ref.watch(habitToneVoiceProvider);
    final voice = eligibility.isLoading ? null : eligibility.asData?.value;
    final needsClone = voice != null && voice.type == null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(needsClone ? '先克隆你的声音' : '试听'),
              trailing: IconButton(
                tooltip: '关闭',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            if (widget.isCurrent())
              eligibility.when(
                skipLoadingOnRefresh: false,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => TextButton(
                  onPressed: _refresh,
                  child: const Text('试听暂不可用，点此重试'),
                ),
                data: (voice) {
                  if (voice.type == null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('试听语气需要使用你自己的 Drama 3 克隆声音。完成克隆后，就可以在这里试听。'),
                        const SizedBox(height: 24),
                        HabitButton(
                          '去克隆声音',
                          onPressed: () => Navigator.pop(context, voice),
                        ),
                      ],
                    );
                  }
                  return _EligiblePreview(
                    key: ValueKey(voice),
                    playback: widget.playback,
                    fetch: (refreshFrom) => widget.fetch(voice, refreshFrom),
                    isCurrent: widget.isCurrent,
                    onAssetChanged: _assetChanged,
                    retryEligibility: _refresh,
                    voice: voice,
                    example: widget.example,
                    playExample: widget.playExample,
                  );
                },
              ),
            ListenableBuilder(
              listenable: widget.playback,
              builder: (_, _) => widget.playback.failed
                  ? const Text('录音播放失败，请重试')
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _EligiblePreview extends StatefulWidget {
  const _EligiblePreview({
    super.key,
    required this.playback,
    required this.fetch,
    required this.isCurrent,
    required this.voice,
    required this.onAssetChanged,
    required this.retryEligibility,
    this.example,
    this.playExample,
  });

  final HabitPlaybackController playback;
  final Future<HabitPreview> Function(String? refreshFrom) fetch;
  final bool Function() isCurrent;
  final HabitPreviewEligibility voice;
  final VoidCallback onAssetChanged, retryEligibility;
  final String? example;
  final VoidCallback? Function(WidgetRef)? playExample;

  @override
  State<_EligiblePreview> createState() => _EligiblePreviewState();
}

class _EligiblePreviewState extends State<_EligiblePreview> {
  HabitPreview? _preview;
  bool _loading = true;
  bool _refreshFailed = false;
  bool _assetInvalid = false;
  String _selectedVersion = '模仿语气';

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _isCurrent =>
      mounted && widget.isCurrent() && ModalRoute.of(context)?.isActive == true;

  Future<void> _load({String? refreshFrom}) async {
    final stopwatch = Stopwatch()..start();
    HabitPreview? next;
    try {
      next = await widget.fetch(refreshFrom);
      if (!_isCurrent) return;
      if (refreshFrom != null) await widget.playback.stop();
    } on ApiCodeFailure catch (error) {
      if ({
        habitPreviewAssetChanged,
        habitPreviewCloneRequired,
      }.contains(error.code)) {
        if (!_isCurrent) return;
        await widget.playback.stop();
        if (!_isCurrent) return;
        setState(() {
          _preview = null;
          _loading = false;
          _assetInvalid = true;
        });
        widget.onAssetChanged();
        return;
      }
    } catch (_) {
      // Keep a still-valid comparison when a normal refresh fails.
    }
    if (!_isCurrent) return;
    if (kDebugMode) {
      debugPrint(
        'habit_preview readyMs=${stopwatch.elapsedMilliseconds} '
        'refresh=${refreshFrom != null} success=${next != null}',
      );
    }
    setState(() {
      _loading = false;
      _preview = next ?? _preview;
      _refreshFailed = refreshFrom != null && next == null;
    });
  }

  void _retryOrRefresh() {
    if (_loading || !_isCurrent) return;
    setState(() {
      _loading = true;
      _refreshFailed = false;
    });
    _load(refreshFrom: _preview?.text);
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    if (preview == null) {
      return _loading
          ? const Center(child: CircularProgressIndicator())
          : TextButton(
              onPressed: _assetInvalid
                  ? widget.retryEligibility
                  : _retryOrRefresh,
              child: const Text('试听暂不可用，点此重试'),
            );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.voice.type == HabitCloneType.quick) ...[
          const Text('当前使用的是快速克隆声音，完成专业克隆后，说话效果会更自然。'),
          const SizedBox(height: 10),
          HabitButton(
            '去做专业克隆',
            primary: false,
            onPressed: () => Navigator.pop(context, widget.voice),
          ),
          const SizedBox(height: 10),
        ],
        HabitCard(child: _previewLine(preview.text)),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                MediaQuery.textScalerOf(context).scale(16) > 24 ||
                constraints.maxWidth < 250;
            final tuned = _version('模仿语气', preview.tuned);
            final plain = _version('不模仿语气', preview.plain);
            return stacked
                ? Column(children: [tuned, const SizedBox(height: 10), plain])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: tuned),
                      const SizedBox(width: 10),
                      Expanded(child: plain),
                    ],
                  );
          },
        ),
        if (widget.example case final example?) ...[
          const SizedBox(height: 10),
          HabitCard(
            child: Consumer(
              builder: (context, ref, _) {
                final play = widget.playExample?.call(ref);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('对照：你本人的原话'),
                  subtitle: Text('“$example”'),
                  trailing: play == null
                      ? null
                      : TextButton(
                          onPressed: () {
                            if (_isCurrent) play();
                          },
                          child: const Text('听原话'),
                        ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (_refreshFailed) ...[
          const HabitTransientNotice(message: '换一句失败，请重试'),
          TextButton(onPressed: _retryOrRefresh, child: const Text('重试')),
        ] else
          HabitButton(
            _loading ? '正在换一句…' : '换一句',
            primary: false,
            onPressed: _loading ? null : _retryOrRefresh,
          ),
      ],
    );
  }

  Widget _previewLine(String text) {
    final tag = RegExp(r'\[[^\[\]\r\n]+\]').firstMatch(text);
    if (tag == null) return Text(text);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, tag.start)),
          TextSpan(
            text: tag.group(0),
            style: const TextStyle(color: habitBlue),
          ),
          TextSpan(text: text.substring(tag.end)),
        ],
      ),
    );
  }

  Widget _version(String title, Uint8List audio) {
    return ListenableBuilder(
      listenable: widget.playback,
      builder: (context, _) {
        final active = widget.playback.isRemotePlaying(title);
        final selected = _selectedVersion == title;
        final actionLabel = active ? '停止「$title」' : '播放「$title」';

        void toggle() {
          if (!_isCurrent) return;
          if (widget.playback.isRemotePlaying(title)) {
            widget.playback.stop();
            return;
          }
          setState(() => _selectedVersion = title);
          widget.playback.playRemote(
            () async => audio,
            'audio/mpeg',
            sourceId: title,
          );
        }

        return Semantics(
          button: true,
          label: actionLabel,
          onTap: toggle,
          excludeSemantics: true,
          child: Tooltip(
            message: actionLabel,
            excludeFromSemantics: true,
            child: SizedBox(
              width: double.infinity,
              child: HabitCard(
                color: selected ? habitBlue : null,
                onTap: toggle,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : null,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: selected ? Colors.white : habitBlue,
                          foregroundColor: selected ? habitBlue : Colors.white,
                          child: Icon(
                            active
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                          ),
                        ),
                        if (active)
                          Icon(
                            Icons.graphic_eq_rounded,
                            color: selected ? Colors.white : habitBlue,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
