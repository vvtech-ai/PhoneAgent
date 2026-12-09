import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/route_provider_scope.dart';
import '../../domain/habit_library.dart';
import '../controller/habit_providers.dart';
import '../controller/habit_watch_sync_controller.dart';
import 'habit_surface.dart';
import 'habit_watch_sync_action.dart';

Future<void> showHabitWatchSheet(BuildContext context, String owner) async {
  final container = ProviderScope.containerOf(context);
  final sheetTopLink = LayerLink();
  await showHabitBottomSheet<void>(
    context: context,
    builder: (_) => RouteProviderScope(
      container: container,
      child: CompositedTransformTarget(
        link: sheetTopLink,
        child: _HabitWatchSheet(owner: owner, sheetTopLink: sheetTopLink),
      ),
    ),
  );
}

class _HabitWatchSheet extends ConsumerWidget {
  const _HabitWatchSheet({required this.owner, required this.sheetTopLink});

  final String owner;
  final LayerLink sheetTopLink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(habitOwnerProvider) == owner;
    final library = current
        ? ref.watch(habitControllerProvider).valueOrNull
        : null;
    final connection = current
        ? ref.watch(habitWatchSyncProvider).connection(library)
        : HabitWatchConnection.checking;
    final explanation = !current
        ? '账号已切换，请关闭后重试。'
        : switch (connection) {
            HabitWatchConnection.unpaired => '未配对 · 请在 iPhone 上配对 Apple Watch。',
            HabitWatchConnection.missingApp =>
              '未安装 · 请在 iPhone 的 Watch App 中安装 PhoneAgent。',
            HabitWatchConnection.disconnected =>
              '暂未连接 · 请让 Apple Watch 靠近 iPhone，然后重试同步。',
            HabitWatchConnection.connected => '已安装 · 可同步 Apple Watch 上保存的录音。',
            _ => connection.label,
          };
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'Apple Watch',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              explanation,
              style: const TextStyle(
                color: habitMuted,
                fontSize: 15,
                height: 1.5,
              ),
            ),
            if (connection == HabitWatchConnection.connected ||
                connection == HabitWatchConnection.disconnected) ...[
              const SizedBox(height: 16),
              HabitWatchSyncAction(
                library: library,
                sheetTopLink: sheetTopLink,
              ),
            ],
            if (connection == HabitWatchConnection.missingApp) ...[
              const SizedBox(height: 16),
              const _HabitWatchInstallGuide(),
            ],
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(foregroundColor: habitBlue),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitWatchInstallGuide extends StatefulWidget {
  const _HabitWatchInstallGuide();

  @override
  State<_HabitWatchInstallGuide> createState() =>
      _HabitWatchInstallGuideState();
}

class _HabitWatchInstallGuideState extends State<_HabitWatchInstallGuide> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => _expanded
      ? Focus(
          autofocus: true,
          skipTraversal: true,
          child: Semantics(
            liveRegion: true,
            child: const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text(
                '打开 iPhone 的「Watch」App，在「我的手表」的「可用 App」里找到 PhoneAgent，点「安装」。',
                style: TextStyle(
                  color: Color(0xff314760),
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
            ),
          ),
        )
      : HabitButton(
          '查看安装方法',
          onPressed: () => setState(() => _expanded = true),
        );
}
