import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/native_tooltip_semantics.dart';
import '../../../../core/widgets/route_provider_scope.dart';
import '../../data/server_habit_repository.dart';
import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_model_support.dart';
import '../widgets/habit_surface.dart';
import '../widgets/habit_watch_sync_action.dart';
import 'habit_pending_page.dart';
import 'habit_profile_page.dart';
import 'habit_storage_page.dart';
import '../widgets/habit_watch_sheet.dart';

enum _HabitMenu { models, storage, watch }

class HabitHomePage extends ConsumerWidget {
  const HabitHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(habitOwnerProvider);
    final binding = ref.watch(habitOwnerBindingProvider);
    final state = owner.isEmpty || !binding.hasValue
        ? const AsyncLoading<HabitLibrary>()
        : ref.watch(habitControllerProvider);
    if (owner.isNotEmpty && binding.hasValue) {
      ref.watch(habitScreeningObservationProvider);
    }
    final library = state.valueOrNull;
    return HabitSurface(
      title: '说话习惯',
      trailing: owner.isEmpty
          ? null
          : _moreMenu(context, ref, owner, library != null),
      bottom: owner.isEmpty
          ? null
          : HabitWatchSyncAction(library: library, showConnectionNotice: true),
      children: [
        if (owner.isEmpty)
          const HabitCard(child: Text('请登录后查看说话习惯'))
        else if (state.hasError || binding.hasError)
          HabitCard(
            child: ListTile(
              title: const Text('录音暂不可用，点此重试'),
              onTap: () {
                if (binding.hasError) {
                  ref.invalidate(habitOwnerBindingProvider);
                } else {
                  ref.read(habitControllerProvider.notifier).refresh();
                }
              },
            ),
          )
        else if (library == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          const HabitModelSupportNotice(),
          const Text(
            '同步手表录音，让助理学习你跟不同联系人怎么说话。',
            style: TextStyle(color: habitMuted, height: 1.5, fontSize: 13),
          ),
          const SizedBox(height: 8),
          HabitCard(
            padding: 0,
            child: ListTile(
              title: const Text('录音待关联'),
              subtitle: const Text('选好对话对象，再开始学习'),
              trailing: Text(
                '${library.recordings.where(library.isPending).length} ›',
              ),
              onTap: () => openHabitPage(context, const HabitPendingPage()),
            ),
          ),
          const HabitSectionLabel('学过的人'),
          if (library.learnedContacts.isNotEmpty)
            HabitCard(
              padding: 0,
              child: Column(
                children: [
                  for (final contact in library.learnedContacts)
                    _contact(context, contact),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _moreMenu(
    BuildContext context,
    WidgetRef ref,
    String owner,
    bool hasLibrary,
  ) => NativeTooltipSemantics(
    child: PopupMenuButton<_HabitMenu>(
      tooltip: '更多',
      icon: const Icon(Icons.more_horiz),
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      menuPadding: EdgeInsets.zero,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      onSelected: (item) {
        if (!context.mounted || ref.read(habitOwnerProvider) != owner) return;
        switch (item) {
          case _HabitMenu.models:
            showHabitSupportedModels(context, ref);
          case _HabitMenu.storage:
            openHabitPage(context, const HabitStoragePage());
          case _HabitMenu.watch:
            showHabitWatchSheet(context, owner);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: _HabitMenu.models, child: Text('支持模型')),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: _HabitMenu.storage,
          enabled:
              hasLibrary &&
              ref.read(habitRepositoryProvider) is ServerHabitRepository,
          child: const Text('录音管理'),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: _HabitMenu.watch,
          child: RouteProviderScope(
            container: ProviderScope.containerOf(context, listen: false),
            child: Consumer(
              builder: (_, ref, _) {
                final ownerReady =
                    ref.watch(habitOwnerProvider) == owner &&
                    ref.watch(habitOwnerBindingProvider).hasValue;
                final connection = ownerReady
                    ? ref.watch(
                        habitControllerProvider.select(
                          (_) => ref
                              .read(habitControllerProvider.notifier)
                              .watchMenuConnection,
                        ),
                      )
                    : null;
                final status = switch (connection) {
                  HabitWatchConnection.unpaired => '未配对',
                  HabitWatchConnection.missingApp => '未安装',
                  HabitWatchConnection.connected ||
                  HabitWatchConnection.disconnected => '已安装',
                  _ => null,
                };
                return Row(
                  children: [
                    const Expanded(child: Text('Apple Watch')),
                    if (status != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        status,
                        style: const TextStyle(color: habitMuted, fontSize: 12),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    ),
  );

  Widget _contact(BuildContext context, HabitContact contact) => ListTile(
    leading: CircleAvatar(child: Text(contact.name.characters.first)),
    title: Text(contact.name),
    subtitle: Text(contact.phone),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => openHabitPage(context, HabitProfilePage(contact: contact)),
  );
}
