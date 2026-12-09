import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/account_session.dart';
import '../features/diy_skill/data/diy_skill_repository.dart';
import 'business_providers.dart';
import 'home_card_preference_providers.dart';
import '../features/home/presentation/controller/diy_home_card_controller.dart';

final diySkillRepositoryProvider = Provider.autoDispose<DiySkillRepository>((
  ref,
) {
  ref.keepAlive();
  return DiySkillRepository(ref.watch(accountApiProvider));
});

final diySkillsProvider = FutureProvider.autoDispose<List<DiySkill>?>((
  ref,
) async {
  // Catalog is optional for servers where the feature is disabled.
  if (ref.watch(loginEpochProvider) == null) return null;
  try {
    final coordinator = ref.watch(diyHomeCardControllerProvider);
    final skills = await ref.watch(diySkillRepositoryProvider).list();
    try {
      await coordinator.synchronize(skills);
    } catch (_) {
      // Catalog remains usable when local preferences need an explicit retry.
    }
    return skills;
  } on ApiHttpFailure catch (error) {
    if (error.statusCode == 404) return null;
    rethrow;
  }
});

final currentDiySkillsProvider = Provider.autoDispose<List<DiySkill>?>((ref) {
  final catalog = ref.watch(diySkillsProvider);
  return catalog.isReloading ? null : catalog.valueOrNull;
});

final diyHomeCardControllerProvider =
    Provider.autoDispose<DiyHomeCardController>((ref) {
      final epoch = ref.watch(loginEpochProvider);
      // The library can outlive the home tab while a visibility update awaits.
      ref.watch(homeControllerProvider.notifier);
      var active = true;
      final controller = DiyHomeCardController(
        preferences: ref.watch(homeCardPreferenceProvider.notifier),
        repository: ref.watch(diySkillRepositoryProvider),
        publicCards: () => ref.read(homeControllerProvider).config.cards,
        current: () =>
            active && epoch != null && ref.read(loginEpochProvider) == epoch,
      );
      ref.onDispose(() {
        active = false;
        controller.close();
      });
      return controller;
    });
