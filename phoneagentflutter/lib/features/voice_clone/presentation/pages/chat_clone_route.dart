import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/chat_clone_providers.dart';
import '../../../../app/business_providers.dart';
import '../../../../app/commerce_providers.dart';
import '../../../../app/agent_context_providers.dart';
import '../../../conversation/domain/tools/conversation_permission.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../commerce/presentation/pages/membership_route.dart';
import '../widgets/clone_entry_membership_gate.dart';
import '../../data/api_professional_clone.dart';
import 'chat_clone_page.dart';

Future<ProfessionalCloneTraining?> openChatClone(
  BuildContext context,
  WidgetRef ref,
  String modelId,
  ProfessionalCloneTraining training, {
  required bool Function() isCurrent,
}) async {
  final allowed = await checkCloneEntryMembership(
    context,
    load: ref.read(commerceRepositoryProvider).membership,
    loadCatalog: ref.read(commerceRepositoryProvider).catalog,
    isCurrent: isCurrent,
    upgrade: () async {
      if (context.mounted && isCurrent()) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const MembershipRoute()),
        );
      }
    },
  );
  if (!allowed || !context.mounted || !isCurrent()) return null;
  final epoch = ref.read(loginEpochProvider);
  return Navigator.of(context).push<ProfessionalCloneTraining>(
    MaterialPageRoute(
      builder: (_) =>
          _ChatCloneRoute(modelId: modelId, training: training, epoch: epoch),
    ),
  );
}

class _ChatCloneRoute extends ConsumerWidget {
  const _ChatCloneRoute({
    required this.modelId,
    required this.training,
    required this.epoch,
  });
  final String modelId;
  final int? epoch;
  final ProfessionalCloneTraining training;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(loginEpochProvider) == epoch;
    if (!current) return _status(context, '会话已变化，请返回后重新进入');
    return ref
        .watch(chatCloneRuntimeProvider((modelId: modelId, training: training)))
        .when(
          loading: () => _status(context, '正在准备声音克隆…'),
          error: (_, __) => _status(context, '声音克隆准备失败，请返回后重试'),
          data: (runtime) => ChatClonePage(
            key: ObjectKey(runtime),
            controller: runtime.controller,
            autoStart: true,
            onGenerated: () {
              if (context.mounted && ref.read(loginEpochProvider) == epoch) {
                Navigator.of(context).pop(runtime.submissionResult());
              }
            },
            onPlayClip: runtime.media.playClip,
            playbackPositions: runtime.media.positions,
            onSeekClip: runtime.media.seekClip,
            onStopClip: runtime.media.stopPlayback,
            onOpenSettings: () async {
              final source = ref.read(conversationPermissionSourceProvider);
              if (source is ConversationPermissionSettingsSource) {
                await (source as ConversationPermissionSettingsSource)
                    .openSettings();
              }
            },
          ),
        );
  }

  Widget _status(BuildContext context, String message) => Scaffold(
    appBar: NativePageAppBar(
      title: '声音克隆',
      textScaler: MediaQuery.textScalerOf(context),
    ),
    body: Center(child: Text(message)),
  );
}
