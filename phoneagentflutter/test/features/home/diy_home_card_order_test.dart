import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/home/domain/home_card_preferences.dart';
import 'package:phone_agent/features/home/domain/home_config.dart';
import 'package:phone_agent/features/home/presentation/controller/diy_home_card_controller.dart';
import 'package:phone_agent/features/home/presentation/controller/home_card_preference_controller.dart';

import '../../support/synthetic_account_api.dart';

const publicCard = HomeCard(
  id: 'ordinary',
  title: '普通技能',
  subtitle: '',
  status: HomeCardStatus.enabled,
  action: HomeAction.skill,
);

DiySkill skill(String id, {bool visible = false}) => DiySkill(
  id: id,
  version: 1,
  name: id,
  rules: '',
  opening: '',
  automaticOpening: true,
  showOnHome: visible,
);

class Store implements HomeCardPreferenceRepository {
  HomeCardPreferences value = const HomeCardPreferences();
  final failWrites = <int>{};
  int writes = 0;
  Completer<HomeCardPreferences>? reading;

  @override
  Future<HomeCardPreferences> read() async =>
      reading == null ? value : reading!.future;

  @override
  Future<void> save(HomeCardPreferences next) async {
    writes++;
    if (failWrites.remove(writes)) throw StateError('disk');
    value = next;
  }
}

class Repository extends DiySkillRepository {
  Repository(this.fixture) : super(fixture.api);
  final SyntheticAccountApi fixture;
  List<DiySkill> skills = [];
  int shows = 0;
  bool failShow = false, loseResponse = false, failRead = false;
  Completer<void>? updating;

  @override
  Future<List<DiySkill>> list() async {
    if (failRead) throw StateError('offline');
    return List.of(skills);
  }

  @override
  Future<void> showOnHome(String id, bool visible) async {
    shows++;
    await updating?.future;
    if (failShow) throw StateError('rejected');
    skills = [
      for (final row in skills)
        row.id == id ? skill(row.id, visible: visible) : row,
    ];
    if (loseResponse) {
      failRead = true;
      throw StateError('lost response');
    }
  }
}

void main() {
  late Store store;
  late Repository repository;
  late HomeCardPreferenceController preferences;
  late DiyHomeCardController controller;
  late bool active;

  void attach() {
    preferences = HomeCardPreferenceController(store);
    controller = DiyHomeCardController(
      preferences: preferences,
      repository: repository,
      publicCards: () => [publicCard],
      current: () => active,
    );
  }

  List<HomeCard> cards() => [
    publicCard,
    ...repository.skills.map((s) => s.card),
  ];
  List<String> shown() => HomeCardPreferencePolicy.project(
    cards(),
    preferences.preferences,
  ).map((c) => c.id).toList();

  setUp(() {
    store = Store();
    repository = Repository(SyntheticAccountApi());
    active = true;
    attach();
  });

  tearDown(() {
    controller.close();
    preferences.dispose();
    repository.fixture.api.close();
  });

  test('migration freezes legacy positions, including hidden skills', () async {
    repository.skills = [skill('old', visible: true), skill('hidden')];
    await controller.synchronize(repository.skills);
    expect(store.value.diyOrderInitialized, isTrue);
    expect(store.value.order, [
      'ordinary',
      'diy-skill-old',
      'diy-skill-hidden',
    ]);
    await controller.setVisible('hidden', true);
    expect(shown(), ['ordinary', 'diy-skill-old', 'diy-skill-hidden']);
  });

  test(
    'new first placement, subsequent additions, user reorder and restart agree',
    () async {
      await controller.synchronize([]);
      repository.skills = [skill('a'), skill('not-yet-added')];
      await controller.setVisible('a', true);
      expect(shown(), ['diy-skill-a', 'ordinary']);
      expect(store.value.order, isNot(contains('diy-skill-not-yet-added')));

      await preferences.reorder(cards(), [
        'ordinary',
        'diy-skill-a',
        'diy-skill-not-yet-added',
      ]);
      await controller.setVisible('a', false);
      await controller.setVisible('a', true);
      expect(shown(), ['ordinary', 'diy-skill-a']);

      repository.skills = [skill('b'), ...repository.skills];
      await controller.setVisible('b', true);
      expect(shown(), ['diy-skill-b', 'ordinary', 'diy-skill-a']);
      controller.close();
      preferences.dispose();
      attach();
      await controller.synchronize(repository.skills);
      expect(shown(), ['diy-skill-b', 'ordinary', 'diy-skill-a']);
    },
  );

  test(
    'preference read completes before legacy classification or update',
    () async {
      store.reading = Completer<HomeCardPreferences>();
      repository.skills = [skill('old')];
      final action = controller.setVisible('old', true);
      await Future<void>.delayed(Duration.zero);
      expect(repository.shows, 0);
      store.reading!.complete(
        const HomeCardPreferences(order: ['ordinary', 'diy-skill-old']),
      );
      await action;
      expect(shown(), ['ordinary', 'diy-skill-old']);
    },
  );

  test(
    'failed local preparation sends no server mutation and can retry',
    () async {
      await controller.synchronize([]);
      repository.skills = [skill('new')];
      store.failWrites.add(store.writes + 1);
      await expectLater(
        controller.setVisible('new', true),
        throwsA(isA<DiyHomeCardFailure>()),
      );
      expect(repository.shows, 0);
      expect(store.value.order, ['ordinary']);
      await controller.setVisible('new', true);
      expect(shown(), ['diy-skill-new', 'ordinary']);
    },
  );

  test(
    'known remote failure keeps old order and clears pending intent',
    () async {
      await controller.synchronize([]);
      repository.skills = [skill('new')];
      repository.failShow = true;
      await expectLater(
        controller.setVisible('new', true),
        throwsA(isA<DiyHomeCardFailure>()),
      );
      expect(store.value.order, ['ordinary']);
      expect(store.value.diyChange, isNull);
      repository.failShow = false;
      await controller.setVisible('new', true);
      expect(shown(), ['diy-skill-new', 'ordinary']);
    },
  );

  test(
    'unknown remote outcome persists intent and restart resolves once',
    () async {
      await controller.synchronize([]);
      repository.skills = [skill('new')];
      repository.loseResponse = true;
      await expectLater(
        controller.setVisible('new', true),
        throwsA(isA<DiyHomeCardFailure>()),
      );
      expect(store.value.diyChange!.cardId, 'diy-skill-new');
      expect(store.value.order, ['ordinary']);
      expect(shown(), ['diy-skill-new', 'ordinary']);
      controller.close();
      preferences.dispose();
      attach();
      repository.failRead = false;
      repository.loseResponse = false;
      await controller.synchronize(repository.skills);
      expect(store.value.diyChange, isNull);
      expect(store.value.order, ['diy-skill-new', 'ordinary']);
      await controller.setVisible('new', true);
      expect(repository.shows, 1);
    },
  );

  test(
    'failed final save retains durable placement, refresh resolves it',
    () async {
      await controller.synchronize([]);
      repository.skills = [skill('new')];
      store.failWrites.add(store.writes + 2);
      await expectLater(
        controller.setVisible('new', true),
        throwsA(isA<DiyHomeCardFailure>()),
      );
      expect(store.value.diyChange, isNotNull);
      expect(shown(), ['diy-skill-new', 'ordinary']);
      await controller.synchronize(repository.skills);
      expect(store.value.order, ['diy-skill-new', 'ordinary']);
      expect(store.value.diyChange, isNull);
      expect(repository.shows, 1);
    },
  );

  test(
    'manual order during an unresolved outcome wins on reconciliation',
    () async {
      await controller.synchronize([]);
      repository.skills = [skill('new')];
      repository.loseResponse = true;
      await expectLater(
        controller.setVisible('new', true),
        throwsA(isA<DiyHomeCardFailure>()),
      );
      await preferences.reorder(cards(), ['ordinary', 'diy-skill-new']);
      expect(shown(), ['ordinary', 'diy-skill-new']);
      repository.failRead = false;
      repository.loseResponse = false;
      await controller.synchronize(repository.skills);
      expect(store.value.diyChange, isNull);
      expect(shown(), ['ordinary', 'diy-skill-new']);
      expect(repository.shows, 1);
    },
  );

  test(
    'idempotent retry keeps a manually positioned visible card in place',
    () async {
      await controller.synchronize([]);
      repository.skills = [skill('new')];
      await controller.setVisible('new', true);
      await preferences.reorder(cards(), ['ordinary', 'diy-skill-new']);
      await controller.setVisible('new', true);
      expect(shown(), ['ordinary', 'diy-skill-new']);
      expect(repository.shows, 1);
    },
  );

  test('duplicate clicks and stale account completion cannot overwrite preferences', () async {
    await controller.synchronize([]);
    repository.skills = [skill('new')];
    repository.updating = Completer<void>();
    final action = controller.setVisible('new', true);
    while (repository.shows == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    await expectLater(
      controller.setVisible('new', true),
      throwsA(isA<DiyHomeCardFailure>()),
    );
    expect(repository.shows, 1);
    active = false;
    controller.close();
    repository.updating!.complete();
    await expectLater(action, throwsA(isA<DiyHomeCardFailure>()));
    expect(store.value.order, ['ordinary']);
    expect(store.value.diyChange, isNotNull);
    expect(preferences.diyBusy, isFalse);
  });
}
