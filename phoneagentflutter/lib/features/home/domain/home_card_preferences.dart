import 'home_config.dart';

class HomeCardPreferences {
  const HomeCardPreferences({
    this.order = const [],
    this.visibility = const {},
    this.diyOrderInitialized = false,
    this.diyChange,
  });
  final List<String> order;
  final Map<String, bool> visibility;
  final bool diyOrderInitialized;
  final DiyHomeChange? diyChange;

  HomeCardPreferences copy({
    List<String>? order,
    Map<String, bool>? visibility,
    bool? diyOrderInitialized,
    DiyHomeChange? diyChange,
    bool clearDiyChange = false,
  }) {
    var change = diyChange ?? this.diyChange;
    if (clearDiyChange) {
      change = null;
    } else if (order != null && change != null && diyChange == null) {
      change = DiyHomeChange(
        skillId: change.skillId,
        cardId: change.cardId,
        visible: change.visible,
        order: order,
      );
    }
    return HomeCardPreferences(
      order: order ?? this.order,
      visibility: visibility ?? this.visibility,
      diyOrderInitialized: diyOrderInitialized ?? this.diyOrderInitialized,
      diyChange: change,
    );
  }
}

/// A durable target allows an interrupted visibility request to be reconciled.
class DiyHomeChange {
  const DiyHomeChange({
    required this.skillId,
    required this.cardId,
    required this.visible,
    required this.order,
  });

  final String skillId, cardId;
  final bool visible;
  final List<String> order;
}

abstract interface class HomeCardPreferenceRepository {
  Future<HomeCardPreferences> read();
  Future<void> save(HomeCardPreferences preferences);
}

abstract final class HomeCardPreferencePolicy {
  static List<HomeCard> ordered(
    List<HomeCard> cards,
    HomeCardPreferences preferences,
  ) {
    final available = cards
        .where((c) => c.status != HomeCardStatus.disabled)
        .toList();
    final byId = {for (final card in available) card.id: card};
    final pending = preferences.diyChange;
    final pendingApplied =
        pending != null &&
        available.any(
          (card) =>
              card.id == pending.cardId &&
              card.defaultVisible == pending.visible,
        );
    final ids = pendingApplied ? pending.order : preferences.order;
    final saved = ids.toSet().where(byId.containsKey).toList();
    return saved.isEmpty
        ? available
        : [
            ...available.where((c) => !saved.contains(c.id)),
            ...saved.map((id) => byId[id]!),
          ];
  }

  static bool visible(HomeCard card, HomeCardPreferences preferences) =>
      card.diyVersion != null
      ? card.defaultVisible
      : preferences.visibility[card.id] ?? card.defaultVisible;
  static List<HomeCard> project(
    List<HomeCard> cards,
    HomeCardPreferences preferences,
  ) => ordered(
    cards,
    preferences,
  ).where((c) => visible(c, preferences)).toList();
  static HomeCardPreferences visibility(
    List<HomeCard> cards,
    HomeCardPreferences current,
    String id,
    bool value,
  ) {
    final card = cards
        .where((c) => c.id == id && c.status != HomeCardStatus.disabled)
        .firstOrNull;
    if (card == null) return current;
    final overrides = Map<String, bool>.of(current.visibility);
    if (value == card.defaultVisible) {
      overrides.remove(id);
    } else {
      overrides[id] = value;
    }
    return current.copy(visibility: overrides);
  }

  static HomeCardPreferences initializeDiyOrder(
    List<HomeCard> cards,
    HomeCardPreferences current,
  ) {
    if (current.diyOrderInitialized) return current;
    final ids = ordered(cards, current).map((card) => card.id).toList();
    return current.copy(
      order: List.unmodifiable({...ids, ...current.order}),
      diyOrderInitialized: true,
    );
  }

  static List<String> diyPlacement(
    List<HomeCard> cards,
    HomeCardPreferences current,
    String id,
    bool visible,
  ) {
    if (current.order.contains(id)) return current.order;
    final eligible = ordered(cards, current).where(
      (card) =>
          card.diyVersion == null ||
          card.defaultVisible ||
          current.order.contains(card.id) ||
          card.id == id,
    );
    final ids = eligible.map((card) => card.id);
    return List.unmodifiable({if (visible) id, ...ids, ...current.order});
  }

  static HomeCardPreferences move(
    List<HomeCard> cards,
    HomeCardPreferences current,
    int from,
    int to,
  ) {
    final ids = ordered(cards, current).map((c) => c.id).toList();
    if (from < 0 || from >= ids.length || to < 0 || to >= ids.length) {
      return current;
    }
    ids.insert(to, ids.removeAt(from));
    return current.copy(order: ids);
  }
}
