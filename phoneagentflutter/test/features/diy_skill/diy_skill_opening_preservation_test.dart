import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_disclosure_header.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_editor_page.dart';

import '../../support/synthetic_account_api.dart';

const rules = '任务准备（与你沟通）\n确认名单\n\n电话沟通（与对方沟通）\n传达通知';
const updated = '$rules\n不作价格承诺';
const skill = DiySkill(
  id: 'notice',
  version: 1,
  name: '通知',
  rules: rules,
  opening: '这次通知谁？',
  automaticOpening: true,
  showOnHome: false,
);

Finder get openingField => find.byWidgetPredicate(
  (w) => w is TextField && w.minLines == 2 && w.decoration?.hintText == null,
);
Finder get supplementField => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == '例如：语气自然一点，对方拒绝就结束。',
);

Future<SyntheticAccountApi> open(
  WidgetTester tester, {
  bool legacy = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  FlutterSecureStorage.setMockInitialValues(
    legacy
        ? {
            'opening-test': jsonEncode({
              'version': 1,
              'reviewing': true,
              'name': skill.name,
              'rules': updated,
              'opening': '草稿中的自定义开场',
              'suggestion': '旧的 AI 建议',
              'automatic': false,
              'syncedRules': rules,
            }),
          }
        : {},
  );
  final api = SyntheticAccountApi();
  addTearDown(api.api.close);
  await tester.pumpWidget(
    MaterialApp(
      home: DiySkillEditorPage(
        repository: DiySkillRepository(api.api),
        draftKey: 'opening-test',
        skill: skill,
        resumeDraft: legacy,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final manual in [false, true]) {
    testWidgets('refine preserves ${manual ? "manual" : "generated"} opening', (
      tester,
    ) async {
      final api = await open(tester);
      expect(openingField, findsOneWidget);
      expect(find.byType(DiySkillDisclosureHeader), findsNothing);
      final expected = manual ? '我自己编写的开场' : skill.opening;
      if (manual) await tester.enterText(openingField, expected);
      api.data = {
        'status': 'READY',
        'draft': {'rules': updated, 'opening': 'AI 更新后的开场'},
      };
      await tester.enterText(supplementField, '不作价格承诺');
      await tap(tester, find.text('更新规则'));
      expect(tester.widget<TextField>(openingField).controller!.text, expected);
      expect(find.text('采用建议'), findsNothing);
      expect(find.text('保留原文'), findsNothing);
      api.data = {};
      await tap(tester, find.text('保存 Skill'));
      expect(api.requests.map((r) => r.path.split('/').last), [
        'refine',
        'diy-skills',
      ]);
      expect(api.requests.last.data['opening'], expected);
      expect(api.requests.last.data['rules'], updated);
    });
  }

  testWidgets('direct rule edits save without opening synchronization', (
    tester,
  ) async {
    final api = await open(tester);
    await tap(tester, find.text('直接修改'));
    final ruleField = find.byWidgetPredicate(
      (w) => w is TextField && w.minLines == 8,
    );
    await tester.enterText(ruleField, updated);
    api.data = {};
    await tap(tester, find.text('保存 Skill'));
    expect(api.requests, hasLength(1));
    expect(api.requests.single.path, endsWith('/diy-skills'));
    expect(api.requests.single.data['opening'], skill.opening);
    expect(api.requests.single.data['rules'], updated);
  });

  testWidgets(
    'legacy draft suggestion does not block saving its current opening',
    (tester) async {
      final api = await open(tester, legacy: true);
      expect(openingField, findsOneWidget);
      expect(
        tester.widget<TextField>(openingField).controller!.text,
        '草稿中的自定义开场',
      );
      expect(find.text('采用建议'), findsNothing);
      api.data = {};
      await tap(tester, find.text('保存 Skill'));
      expect(api.requests, hasLength(1));
      expect(api.requests.single.path, endsWith('/diy-skills'));
      expect(api.requests.single.data['opening'], '草稿中的自定义开场');
      expect(api.requests.single.data['rules'], updated);
    },
  );
}
