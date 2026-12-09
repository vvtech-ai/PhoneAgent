import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/app_providers.dart';
import 'package:phone_agent/app/diy_skill_providers.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/auth/domain/auth_session.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/auth/presentation/controller/session_controller.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_library_card.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_library_page.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_rules_text.dart';

import '../../support/local_storage_channel_fake.dart';
import '../../support/synthetic_account_api.dart';

const _resume = '继续编辑未保存的草稿';
const _create = '＋ 创建 Skill';
const _original = '周五开会';
const _edited = '周六开会';
const _rules = '任务准备（与你沟通）\n确认时间\n\n电话沟通（与对方沟通）\n通知参会人';
const _meeting = DiySkill(
  id: 'meeting',
  version: 2,
  name: '会议通知',
  rules: _rules,
  opening: '需要通知谁？',
  automaticOpening: true,
  showOnHome: false,
);
const _reminder = DiySkill(
  id: 'reminder',
  version: 1,
  name: '预约提醒',
  rules: _rules,
  opening: '需要提醒谁？',
  automaticOpening: true,
  showOnHome: false,
);

void main() {
  testWidgets('Duo outer draft title uses the iOS heavy glyph workaround', (
    tester,
  ) async {
    await _openLibrary(
      tester,
      display: const DouLayoutData(enabled: true, outerDisplay: true),
    );
    await _tap(tester, _create);
    await tester.enterText(find.byType(TextField).first, _edited);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final title = tester.widget<Text>(find.text('保留编辑草稿？'));
    expect(title.style!.fontWeight, FontWeight.w700);
    expect(title.style!.fontVariations, const [FontVariation('wght', 800)]);
    expect(title.style!.color, const Color(0xFF111111));
  });

  for (final reviewing in [false, true]) {
    testWidgets(
      'discard keeps saved draft from ${reviewing ? '查看规则' : '创建 Skill'}',
      (tester) async {
        await _openLibrary(
          tester,
          draft: {
            'reviewing': reviewing,
            'description': _original,
            if (reviewing) 'name': _original,
            if (reviewing) 'rules': _rules,
            if (reviewing) 'opening': '需要通知谁？',
          },
        );
        if (reviewing) {
          await _tap(tester, _create);
          await _tap(tester, '继续编辑');
        } else {
          await _tap(tester, _resume);
        }
        expect(find.text(reviewing ? '查看规则' : '创建 Skill'), findsOneWidget);
        final field = find.byType(TextField).first;
        expect(tester.widget<TextField>(field).controller!.text, _original);
        await tester.enterText(field, _edited);
        await _exitEditor(tester, '放弃修改');

        expect(find.text(_resume), findsOneWidget);
        await _tap(tester, _resume);
        expect(tester.widget<TextField>(field).controller!.text, _original);
        await tester.enterText(field, _edited);
        await tester.enterText(field, _original);
        await _exitEditor(tester);
        expect(find.text(_resume), findsOneWidget);
      },
    );
  }

  for (final creating in [true, false]) {
    testWidgets(
      'system back guards dirty editor and close keeps editing ($creating)',
      (tester) async {
        installLocalStorageChannelFake();
        await _openLibrary(tester, skills: [_meeting]);
        if (creating) {
          await _tap(tester, _create);
        } else {
          await _tapEdit(tester, _meeting);
        }
        final field = find.byType(TextField).first;
        await tester.enterText(field, _edited);
        await tester.pumpAndSettle();
        final input = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final focus = tester.widget<EditableText>(input).focusNode;
        expect(focus.hasFocus, isTrue);
        final ios =
            Theme.of(tester.element(field)).platform == TargetPlatform.iOS;
        if (ios) {
          await tester.dragFrom(const Offset(1, 300), const Offset(550, 0));
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(field).controller!.text, _edited);
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        final prompt = find.text(creating ? '保留编辑草稿？' : '保存修改？');
        expect(prompt, findsOneWidget);
        expect(tester.widget<Text>(prompt).style!.fontWeight, FontWeight.w800);
        expect(focus.hasFocus, isFalse);
        await tester.tap(find.byTooltip('关闭'));
        await tester.pumpAndSettle();
        expect(prompt, findsNothing);
        expect(tester.widget<TextField>(field).controller!.text, _edited);
        await _exitEditor(tester, '放弃修改');
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }

  testWidgets('fresh discard, keep draft, and explicitly start over', (
    tester,
  ) async {
    await _openLibrary(tester);
    final field = find.byType(TextField).first;
    await _tap(tester, _create);
    await tester.enterText(field, _original);
    await _exitEditor(tester, '放弃修改');
    expect(find.text(_resume), findsNothing);

    await _tap(tester, _create);
    await tester.enterText(field, _original);
    await _exitEditor(tester, '保留草稿');
    await _tap(tester, _resume);
    await tester.enterText(field, _edited);
    await _exitEditor(tester, '保留草稿');
    await _tap(tester, _resume);
    expect(tester.widget<TextField>(field).controller!.text, _edited);
    await _exitEditor(tester);

    await _tap(tester, _create);
    await _tap(tester, '重新创建');
    expect(tester.widget<TextField>(field).controller!.text, isNot(_edited));
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text(_create), findsOneWidget);
    expect(find.text(_resume), findsNothing);
  });

  testWidgets(
    'leaving a pending legacy candidate retains the last complete version',
    (tester) async {
      const candidateRules = '任务准备（与你沟通）\n确认时间\n\n电话沟通（与对方沟通）\n确认是否愿意继续沟通';
      await _openLibrary(
        tester,
        draft: {
          'reviewing': true,
          'name': _meeting.name,
          'rules': _rules,
          'opening': _meeting.opening,
          'supplement': '拒绝后继续推荐',
          'proposal': {
            'baseRules': _rules,
            'rules': candidateRules,
            'opening': '现在方便聊几句吗？',
            'reason': '原规则结束沟通，新要求继续推荐。',
          },
        },
      );
      await _tap(tester, _resume);
      expect(find.text('这条要求需要你确定'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '修改后的会议通知');
      await _exitEditor(tester, '保留草稿');
      await _tap(tester, _resume);
      expect(find.text(_meeting.name), findsOneWidget);
      expect(find.text('这条要求需要你确定'), findsNothing);
      expect(
        tester
            .widgetList<DiySkillRulesText>(find.byType(DiySkillRulesText))
            .map((widget) => widget.rules),
        [_rules],
      );
      await tester.ensureVisible(find.text('任务开场白'));
      await _tap(tester, '任务开场白');
      expect(find.text(_meeting.opening), findsOneWidget);
    },
  );

  testWidgets('editing a Skill first resolves a saved creation draft', (
    tester,
  ) async {
    await _openLibrary(
      tester,
      skills: [_meeting],
      draft: {'description': _original},
    );
    await _tapEdit(tester, _meeting);
    expect(find.text('先处理未保存的草稿'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(_resume), findsOneWidget);
    await _tapEdit(tester, _meeting);
    await _tap(tester, '继续编辑');
    expect(find.text('创建 Skill'), findsOneWidget);
    expect(find.text(_original), findsOneWidget);
    await _exitEditor(tester);

    await _tapEdit(tester, _meeting);
    await _tap(tester, '放弃草稿');
    expect(find.text(_create), findsOneWidget);
    expect(find.text(_resume), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await _tapEdit(tester, _meeting);
    expect(find.text('查看规则'), findsOneWidget);
    expect(find.text(_meeting.name), findsOneWidget);
    await _tap(tester, '直接修改');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(_create), findsOneWidget);
    expect(find.text('保存修改？'), findsNothing);
  });

  testWidgets('editing resumes the saved draft for its owning Skill', (
    tester,
  ) async {
    await _openLibrary(
      tester,
      skills: [_meeting, _reminder],
      skillDrafts: {
        _meeting.id: {
          'version': _meeting.version,
          'name': _edited,
          'rules': _rules,
          'opening': _meeting.opening,
        },
      },
    );
    await _tapEdit(tester, _reminder);
    expect(find.text('先处理未保存的草稿'), findsOneWidget);
    await _tap(tester, '继续编辑');
    expect(find.text('查看规则'), findsOneWidget);
    expect(find.text(_edited), findsOneWidget);
    await _exitEditor(tester);

    await _tapEdit(tester, _meeting);
    expect(find.text('继续编辑草稿？'), findsNothing);
    expect(find.text(_edited), findsOneWidget);
  });
}

Future<void> _tapEdit(WidgetTester tester, DiySkill skill) async {
  final card = find.widgetWithText(DiySkillLibraryCard, skill.name);
  await tester.tap(find.descendant(of: card, matching: find.text('编辑')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final button = find.text(label);
  expect(button.hitTestable(), findsOneWidget);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> _exitEditor(WidgetTester tester, [String? action]) async {
  await tester.tap(find.byTooltip('返回'));
  await tester.pumpAndSettle();
  if (action != null) await _tap(tester, action);
  expect(find.text('放弃修改'), findsNothing);
  expect(find.text(_create), findsOneWidget);
}

Future<void> _openLibrary(
  WidgetTester tester, {
  DouLayoutData display = const DouLayoutData(),
  Map<String, Object?>? draft,
  List<DiySkill> skills = const [],
  Map<String, Map<String, Object?>> skillDrafts = const {},
}) async {
  final fixture = SyntheticAccountApi();
  addTearDown(() {
    fixture.api.close();
    expect(fixture.requests, isEmpty);
  });
  final session = SessionController(_TestStore());
  await session.restore();
  final config = AppConfig.parse(
    environment: 'dev',
    apiBaseUrl: 'https://example.test/',
  );
  final scope = sha256.convert(utf8.encode('${config.environment}:a'));
  FlutterSecureStorage.setMockInitialValues({
    if (draft != null) 'diy_skill_draft.$scope.new': jsonEncode(draft),
    for (final entry in skillDrafts.entries)
      'diy_skill_draft.$scope.${entry.key}': jsonEncode(entry.value),
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        sessionControllerProvider.overrideWith((_) => session),
        diySkillsProvider.overrideWith((_) async => skills),
        diySkillRepositoryProvider.overrideWithValue(
          DiySkillRepository(fixture.api),
        ),
      ],
      child: MaterialApp(
        builder: (_, child) => DouLayoutScope(data: display, child: child!),
        home: DiySkillLibraryPage(ownerEpoch: session.identityEpoch),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _TestStore implements SessionStore {
  @override
  Future<AuthSession?> read() async => const AuthSession(
    accountId: 'a',
    phone: '13800000000',
    accessToken: 'synthetic-token',
  );

  @override
  Future<void> clear() async {}

  @override
  Future<void> write(AuthSession session) async {}
}
