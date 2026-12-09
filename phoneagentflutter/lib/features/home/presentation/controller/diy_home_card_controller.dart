import '../../../diy_skill/data/diy_skill_repository.dart';
import '../../domain/home_card_preferences.dart';
import '../../domain/home_config.dart';
import 'home_card_preference_controller.dart';

class DiyHomeCardFailure implements Exception {
  const DiyHomeCardFailure(this.message);
  final String message;
}

/// Coordinates server-owned visibility and account-local placement.
class DiyHomeCardController {
  DiyHomeCardController({
    required this.preferences,
    required this.repository,
    required this.publicCards,
    required this.current,
  });

  final HomeCardPreferenceController preferences;
  final DiySkillRepository repository;
  final List<HomeCard> Function() publicCards;
  final bool Function() current;
  Future<void>? _synchronizing;
  bool _closed = false;
  bool _changing = false;

  void close() => _closed = true;

  void _requireCurrent() {
    if (_closed || !current()) throw StateError('Home card owner changed');
  }

  List<HomeCard> _cards(List<DiySkill> skills) => [
    ...publicCards(),
    ...skills.map((skill) => skill.card),
  ];

  Future<void> synchronize(List<DiySkill> skills) {
    if (_changing || _closed) return Future.value();
    return _synchronizing ??= _synchronize(skills)
        .whenComplete(() => _synchronizing = null);
  }

  Future<void> _synchronize(List<DiySkill> skills) async {
    await preferences.beginDiyUpdate();
    try {
      _requireCurrent();
      await _settlePending(skills);
      _requireCurrent();
      final before = preferences.preferences;
      final baseline = HomeCardPreferencePolicy.initializeDiyOrder(
        _cards(skills),
        before,
      );
      if (!identical(before, baseline)) {
        await preferences.saveDiyOrder(baseline);
      }
    } finally {
      preferences.endDiyUpdate();
    }
  }

  Future<void> setVisible(String skillId, bool visible) async {
    final syncing = _synchronizing;
    if (syncing != null) {
      try {
        await syncing;
      } catch (_) {
        // Explicit actions retry a failed initial snapshot.
      }
    }
    _requireCurrent();
    if (_changing) {
      throw const DiyHomeCardFailure('首页卡片正在更新，请稍后重试');
    }
    _changing = true;
    var locked = false;
    try {
      await preferences.beginDiyUpdate();
      locked = true;
      _requireCurrent();
      final skills = await repository.list();
      _requireCurrent();
      await _settlePending(skills);
      _requireCurrent();
      final cards = _cards(skills);
      final baseline = HomeCardPreferencePolicy.initializeDiyOrder(
        cards,
        preferences.preferences,
      );
      if (!identical(baseline, preferences.preferences)) {
        await preferences.saveDiyOrder(baseline);
      }
      _requireCurrent();
      final skill = skills.where((skill) => skill.id == skillId).firstOrNull;
      if (skill == null) {
        throw const DiyHomeCardFailure('Skill 已不可用，请刷新后重试');
      }
      if (skill.showOnHome == visible) return;

      final change = DiyHomeChange(
        skillId: skill.id,
        cardId: skill.card.id,
        visible: visible,
        order: HomeCardPreferencePolicy.diyPlacement(
          cards,
          preferences.preferences,
          skill.card.id,
          visible,
        ),
      );
      await preferences.saveDiyOrder(
        preferences.preferences.copy(diyChange: change),
      );
      _requireCurrent();
      try {
        await repository.showOnHome(skillId, visible);
      } catch (_) {
        _requireCurrent();
        // A lost response can still correspond to a committed server update.
        final latest = await repository.list();
        _requireCurrent();
        await _settlePending(latest);
        final confirmed = latest.any(
          (skill) => skill.id == skillId && skill.showOnHome == visible,
        );
        if (!confirmed) {
          throw const DiyHomeCardFailure('首页显示状态未更新，请重试');
        }
        return;
      }
      _requireCurrent();
      await preferences.saveDiyOrder(
        preferences.preferences.copy(order: change.order, clearDiyChange: true),
      );
    } on DiyHomeCardFailure {
      rethrow;
    } catch (_) {
      throw const DiyHomeCardFailure('首页卡片更新尚未完成，已保留排序，请重试');
    } finally {
      _changing = false;
      if (locked) preferences.endDiyUpdate();
    }
  }

  Future<void> _settlePending(List<DiySkill> skills) async {
    final state = preferences.preferences;
    final pending = state.diyChange;
    if (pending == null) return;
    final matches = skills.any(
      (skill) =>
          skill.id == pending.skillId && skill.showOnHome == pending.visible,
    );
    await preferences.saveDiyOrder(
      state.copy(
        order: matches ? pending.order : state.order,
        clearDiyChange: true,
      ),
    );
    _requireCurrent();
  }
}
