import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/business_providers.dart';
import '../../../../app/diy_skill_providers.dart';
import '../../../../app/home_card_preference_providers.dart';
import '../../../../core/design/native_notice.dart';
import '../../domain/home_card_preferences.dart';
import '../controller/diy_home_card_controller.dart';
import '../widgets/skill_card_restore_dialog.dart';
import '../widgets/skill_card_settings_screen.dart';

class HomeCardPreferencesRoute extends ConsumerWidget {
  const HomeCardPreferencesRoute({super.key, required this.ownerEpoch});
  final int? ownerEpoch;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final epoch = ref.watch(loginEpochProvider);
    ref.listen(loginEpochProvider, (_, next) {
      if (next != ownerEpoch) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
    if (epoch != ownerEpoch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            ModalRoute.of(context)?.isCurrent == true &&
            Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      });
      return const Scaffold(body: Center(child: Text('账号已切换')));
    }
    final config = ref.watch(homeControllerProvider).config;
    final controller = ref.watch(homeCardPreferenceProvider);
    final diy = ref.watch(currentDiySkillsProvider);
    final available = [
      ...config.cards,
      if (diy != null) ...diy.map((skill) => skill.card),
    ];
    final cards = HomeCardPreferencePolicy.ordered(
      available,
      controller.preferences,
    );
    return SkillCardSettingsScreen(
      cards: cards,
      preferences: controller.preferences,
      ready: controller.ready && !controller.readFailed && !controller.diyBusy,
      readFailed: controller.readFailed,
      notice: controller.notice,
      onBack: () => Navigator.maybePop(context),
      onRetry: controller.retry,
      onVisible: (id, visible) async {
        final card = cards.where((card) => card.id == id).firstOrNull;
        if (card?.diyVersion == null) {
          await controller.visibility(available, id, visible);
          return;
        }
        try {
          await ref
              .read(diyHomeCardControllerProvider)
              .setVisible(card!.skillId!, visible);
          if (context.mounted && ref.read(loginEpochProvider) == ownerEpoch) {
            ref.invalidate(diySkillsProvider);
          }
        } catch (error) {
          if (context.mounted && ref.read(loginEpochProvider) == ownerEpoch) {
            ref.invalidate(diySkillsProvider);
            showNativeNotice(
              context,
              error is DiyHomeCardFailure ? error.message : '首页卡片更新失败，请重试',
            );
          }
        }
      },
      onReorder: (from, to) {
        final ids = cards.map((card) => card.id).toList();
        ids.insert(to > from ? to - 1 : to, ids.removeAt(from));
        controller.reorder(available, ids);
      },
      onRestore: () async {
        final confirmed = await confirmSkillCardRestore(context);
        if (confirmed &&
            context.mounted &&
            ref.read(loginEpochProvider) == ownerEpoch) {
          await controller.reset();
        }
      },
    );
  }
}
