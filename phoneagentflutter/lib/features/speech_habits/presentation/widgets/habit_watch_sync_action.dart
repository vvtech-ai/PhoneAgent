import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/native_notice.dart';
import '../../domain/habit_library.dart';
import '../controller/habit_providers.dart';
import '../controller/habit_watch_sync_controller.dart';
import 'habit_surface.dart';

class HabitWatchSyncAction extends ConsumerStatefulWidget {
  const HabitWatchSyncAction({
    super.key,
    required this.library,
    this.showConnectionNotice = false,
    this.sheetTopLink,
  });

  final HabitLibrary? library;
  final bool showConnectionNotice;
  final LayerLink? sheetTopLink;

  @override
  ConsumerState<HabitWatchSyncAction> createState() =>
      _HabitWatchSyncActionState();
}

class _HabitWatchSyncActionState extends ConsumerState<HabitWatchSyncAction> {
  final _noticeOwner = Object();
  final _actionLink = LayerLink();
  String? _owner;
  int? _request;
  HabitWatchSyncController? _controller;
  bool _presentedEmpty = false;
  bool _presentedWakeWatch = false;

  @override
  void dispose() {
    scheduleMicrotask(() => dismissNativeNotice(owner: _noticeOwner));
    super.dispose();
  }

  void _present(HabitWatchSyncRequest sync, bool current) {
    final controller = ref.read(habitWatchSyncProvider.notifier);
    final owner = ref.watch(habitOwnerProvider);
    final changed =
        _owner != owner ||
        _request != sync.number ||
        !identical(_controller, controller);
    _owner = owner;
    _request = sync.number;
    _controller = controller;
    final feedback = sync.feedback(widget.library);
    final isDuo = DouLayoutScope.dataOf(context).enabled;
    final sheetAnchor = isDuo ? null : widget.sheetTopLink;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (changed ||
          !current ||
          (_presentedEmpty && feedback?.empty != true) ||
          (_presentedWakeWatch && feedback?.wakeWatch != true)) {
        dismissNativeNotice(owner: _noticeOwner);
        _presentedEmpty = false;
        _presentedWakeWatch = false;
      }
      if (owner.isEmpty ||
          feedback == null ||
          ModalRoute.isCurrentOf(context) != true ||
          !identical(ref.read(habitWatchSyncProvider.notifier), controller) ||
          ref.read(habitOwnerProvider) != owner ||
          ref.read(habitWatchSyncProvider).feedback(widget.library)?.message !=
              feedback.message ||
          !controller.claimFeedback(sync.number, feedback.message)) {
        return;
      }
      dismissNativeNotice(owner: _noticeOwner);
      _presentedEmpty = feedback.empty;
      _presentedWakeWatch = feedback.wakeWatch;
      showNativeNotice(
        context,
        feedback.message,
        owner: _noticeOwner,
        pill: true,
        duration: feedback.wakeWatch
            ? const Duration(seconds: 3)
            : const Duration(milliseconds: 1800),
        anchor: (
          link: sheetAnchor ?? _actionLink,
          followerAlignment: sheetAnchor == null
              ? Alignment.bottomCenter
              : Alignment.center,
          offset: sheetAnchor == null
              ? Offset(0, isDuo ? -12 : -8)
              : Offset.zero,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.library;
    final sync = ref.watch(habitWatchSyncProvider);
    _present(sync, ModalRoute.isCurrentOf(context) == true);
    final busy = sync.isBusy(library);
    // The Watch app can be unreachable for immediate messages while it
    // continues recording in the background.
    final showInstallNotice =
        widget.showConnectionNotice &&
        sync.connection(library) == HabitWatchConnection.missingApp;
    const noticeStyle = TextStyle(color: habitMuted, fontSize: 12);
    return CompositedTransformTarget(
      link: _actionLink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HabitButton(
            busy ? '正在同步…' : '同步录音',
            onPressed: busy || library == null
                ? null
                : () => ref.read(habitWatchSyncProvider.notifier).sync(library),
          ),
          if (sync.currentProgress(library)
              case HabitWatchSyncProgress(
                phase: HabitWatchSyncPhase.transferring,
                foregroundTransfer: true,
                :final total,
                :final received,
              )
              when total != null)
            Semantics(
              liveRegion: true,
              child: Text('正在同步，已接收 $received/$total 条录音', style: noticeStyle),
            ),
          if (sync.feedback(library)?.empty == true)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                '手表每 10 分钟保存一段录音，刚录的内容稍后同步。',
                style: noticeStyle,
                textAlign: TextAlign.center,
              ),
            ),
          if (showInstallNotice)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.link_off, size: 16, color: Color(0xff545963)),
                      SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Apple Watch 已断开',
                          style: TextStyle(
                            color: habitMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '• 请先在 Apple Watch 上安装 PhoneAgent。',
                    style: noticeStyle,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
