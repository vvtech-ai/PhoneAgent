import 'package:phone_agent/core/design/keyboard_dismiss_surface.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/domain/diy_skill_rules.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_editor_page.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_rules_text.dart';

import '../../support/synthetic_account_api.dart';

const _ruleText = '任务准备（与你沟通）\n确认名单\n\n电话沟通（与对方沟通）\n只邀约线上看房';
const _skill = DiySkill(
  id: 'skill-test',
  version: 3,
  name: '看房邀约',
  rules: _ruleText,
  opening: '本次要联系谁？',
  automaticOpening: true,
  showOnHome: false,
);

void main() {
  test(
    'generated draft is rejected before an overlong opening can be applied',
    () async {
      final api = SyntheticAccountApi();
      addTearDown(api.api.close);
      api.data = {
        'status': 'READY',
        'draft': {'name': '通知', 'rules': _ruleText, 'opening': '字' * 101},
      };
      await expectLater(
        DiySkillRepository(api.api).draft('generate', {'description': '通知大家'}),
        throwsA(isA<DiySkillDraftFailure>()),
      );
    },
  );

  for (final action in ['generate', 'refine', 'opening/suggest']) {
    test(
      '$action validates code points before publishing a whole candidate',
      () async {
        final api = SyntheticAccountApi();
        addTearDown(api.api.close);
        final repository = DiySkillRepository(api.api);
        for (final size in [100, 101]) {
          api.data = {
            'status': action == 'refine' ? 'CONFLICT' : 'READY',
            'reason': '已有规则限制',
            'draft': {'name': '通知', 'rules': _ruleText, 'opening': '𠮷' * size},
          };
          final result = repository.draft(action, {'description': '通知大家'});
          if (size == 100) {
            expect((await result)['draft']['opening'], '𠮷' * size);
          } else {
            await expectLater(result, throwsA(isA<DiySkillDraftFailure>()));
          }
        }
      },
    );
  }

  test('full rule limit includes headings and normalized newlines', () async {
    final api = SyntheticAccountApi();
    addTearDown(api.api.close);
    final repository = DiySkillRepository(api.api);
    for (final size in [2000, 2001]) {
      final normalized = _ruleText + '𠮷' * (size - _ruleText.runes.length);
      api.data = {
        'status': 'READY',
        'draft': {
          'name': '通知',
          'rules': normalized.replaceAll('\n', '\r\n'),
          'opening': '联系谁？',
        },
      };
      final result = repository.draft('generate', {'description': '通知大家'});
      if (size == 2000) {
        expect((await result)['draft']['rules'], normalized);
      } else {
        await expectLater(result, throwsA(isA<DiySkillDraftFailure>()));
      }
    }
  });

  testWidgets(
    'creation blank tap dismisses and page drag respects scroll range',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 550);
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({});
      final fixture = SyntheticAccountApi();
      addTearDown(fixture.api.close);
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => KeyboardDismissSurface(child: child!),
          home: DiySkillEditorPage(
            repository: DiySkillRepository(fixture.api),
            draftKey: 'creation-focus',
          ),
        ),
      );
      final field = find.byType(EditableText);
      await tester.enterText(field, '帮我联系客户');
      await tester.pumpAndSettle();
      final focus = tester.widget<EditableText>(field).focusNode;
      expect(focus.hasFocus, isTrue);
      final page = tester.getRect(find.byKey(const ValueKey(false)));
      final blank = Offset(page.left + 5, page.center.dy);
      await tester.tapAt(blank);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      await tester.tap(field);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const ValueKey(false)),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final canScroll = position.maxScrollExtent > position.minScrollExtent;
      await tester.dragFrom(blank, const Offset(0, -65));
      await tester.pumpAndSettle();
      expect(focus.hasFocus, canScroll);
      expect(tester.widget<EditableText>(field).controller.text, '帮我联系客户');
    },
  );

  testWidgets('generation retains the submitted request and each answer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final fixture = SyntheticAccountApi();
    addTearDown(fixture.api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DiySkillEditorPage(
          repository: DiySkillRepository(fixture.api),
          draftKey: 'generate-clarification',
        ),
      ),
    );
    const description = '帮我联系客户';
    const firstQuestion = '想联系客户做什么？';
    const secondQuestion = '这次希望安排哪种看房方式？';
    final fields = find.byType(TextField);
    final generate = find.text('生成规则');
    fixture.data = {'status': 'NEEDS_CLARIFICATION', 'question': firstQuestion};
    await tester.enterText(fields.first, description);
    await tester.pump();
    expect(find.text('${description.runes.length} / 1000'), findsOneWidget);
    await tester.tap(generate);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(find.text('你的需求'), findsOneWidget);
    expect(find.text('${description.runes.length} / 1000'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color ==
                const Color(0xFFE9EDF2),
      ),
      findsOneWidget,
    );
    expect(find.text(description), findsOneWidget);
    expect(fields, findsOneWidget);
    expect(tester.widget<TextField>(fields.last).focusNode!.hasFocus, isTrue);
    expect(find.text(firstQuestion).hitTestable(), findsOneWidget);
    expect(
      tester.widget<TextField>(fields.last).decoration!.hintText,
      '补充一句即可',
    );
    expect(fields.last.hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text(firstQuestion)).dy,
      lessThan(tester.getTopLeft(fields.last).dy),
    );

    fixture.data = {
      'status': 'NEEDS_CLARIFICATION',
      'question': secondQuestion,
    };
    await tester.enterText(fields.last, '想约看房');
    await tester.pump();
    await tester.tap(generate);
    await tester.pumpAndSettle();
    expect(find.text('想约看房'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color ==
                const Color(0xFFE9EDF2),
      ),
      findsNWidgets(2),
    );
    expect(find.text(secondQuestion).hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('想约看房')).dy,
      lessThan(tester.getTopLeft(find.text(secondQuestion)).dy),
    );
    expect(tester.widget<TextField>(fields.last).controller!.text, isEmpty);

    fixture.data = {
      'status': 'READY',
      'draft': {
        'name': _skill.name,
        'rules': _ruleText,
        'opening': _skill.opening,
      },
    };
    await tester.enterText(fields.last, '先生成一版看看');
    await tester.pump();
    await tester.tap(generate);
    await tester.pumpAndSettle();
    expect(find.text('查看规则'), findsOneWidget);
    expect(fixture.requests.last.data, {
      'description': description,
      'clarification': '先生成一版看看',
      'clarificationTurns': [
        {'question': firstQuestion, 'answer': '想约看房'},
        {'question': secondQuestion, 'answer': '先生成一版看看'},
      ],
    });
  });

  testWidgets('generated rules and opening save through the JSON API', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final fixture = SyntheticAccountApi();
    addTearDown(fixture.api.close);
    fixture.data = {
      'status': 'READY',
      'draft': {'name': '看房邀约', 'rules': _ruleText, 'opening': '本次要联系谁？'},
    };
    bool? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => DiySkillEditorPage(
                      repository: DiySkillRepository(fixture.api),
                      draftKey: 'local-save',
                    ),
                  ),
                );
              },
              child: const Text('打开编辑器'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开编辑器'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('生成规则'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
      _ruleText,
    );
    expect(find.text('查看规则'), findsOneWidget);
    final save = find.text('保存 Skill');
    final opening = '𠮷' * 100;
    final excess = '𠮷' * 101;
    final notice = find.text('内容由AI生成');
    final disclosure = find.text('任务开场白');
    expect(notice, findsOneWidget);
    expect(
      tester.getTopLeft(notice).dy,
      greaterThan(tester.getBottomLeft(find.byType(DiySkillRulesText)).dy),
    );
    expect(
      tester.getBottomLeft(notice).dy,
      lessThan(tester.getTopLeft(disclosure).dy),
    );
    await tester.ensureVisible(disclosure);
    await tester.tap(disclosure);
    await tester.pumpAndSettle();
    final openingField = find.byType(TextField).at(1);
    await tester.enterText(openingField, excess);
    await tester.pump();
    expect(find.text('101 / 100'), findsOneWidget);
    await tester.tap(save);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('任务开场白超过 100 字，请减少 1 字'), findsOneWidget);
    expect(fixture.requests, hasLength(1));
    expect(tester.widget<TextField>(openingField).controller!.text, excess);
    await tester.enterText(openingField, opening);
    await tester.pump();
    expect(find.text('100 / 100'), findsOneWidget);
    expect(save.hitTestable(), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved, isTrue);
    expect(fixture.requests.map((request) => request.path.split('/').last), [
      'generate',
      'diy-skills',
    ]);
    final data = fixture.requests.last.data as Map;
    expect(data['rules'], _ruleText);
    expect(data['opening'], opening);
    expect(data['baseVersion'], 0);
  });

  testWidgets('rule editing preserves empty, malformed and excess text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final fixture = SyntheticAccountApi();
    addTearDown(fixture.api.close);
    fixture.data = {
      'status': 'READY',
      'draft': {
        'name': _skill.name,
        'rules': _ruleText,
        'opening': _skill.opening,
      },
    };
    await tester.pumpWidget(
      MaterialApp(
        home: DiySkillEditorPage(
          repository: DiySkillRepository(fixture.api),
          draftKey: 'validate',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('生成规则'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('直接修改'));
    await tester.pumpAndSettle();

    final ruleField = find.byType(TextField).at(1);
    final save = find.text('保存 Skill');
    for (final (input, error) in [
      ('', '请填写 Skill 规则'),
      ('任务准备（与你沟通）\n确认名单', '请依次保留'),
      ('$_ruleText${'𠮷' * (2001 - _ruleText.runes.length)}', '请减少 1 字'),
    ]) {
      await tester.enterText(ruleField, input);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      await tester.tap(save);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.textContaining(error), findsOneWidget);
      expect(tester.widget<TextField>(ruleField).controller!.text, input);
      expect(find.text('查看规则'), findsOneWidget);
      expect(fixture.requests, hasLength(1));
      await tester.pump(const Duration(seconds: 3));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('review keeps input when scrolling the field or the page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final fixture = SyntheticAccountApi();
    addTearDown(fixture.api.close);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => KeyboardDismissSurface(child: child!),
        home: DiySkillEditorPage(
          repository: DiySkillRepository(fixture.api),
          draftKey: 'review-scroll',
          skill: _skill,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('补充描述'));
    await tester.pumpAndSettle();
    final input = find.byType(TextField).last;
    final supplement = tester.widget<TextField>(input);
    expect(supplement.focusNode!.hasFocus, isTrue);
    final text = List.filled(14, '保持语气自然').join('\n');
    await tester.enterText(input, text);
    await tester.pumpAndSettle();
    await tester.dragFrom(tester.getCenter(input), const Offset(0, 85));
    await tester.pumpAndSettle();
    expect(supplement.focusNode!.hasFocus, isTrue);
    final scrollView = find.byKey(const ValueKey(true));
    final page = tester.getRect(scrollView);
    await tester.dragFrom(
      Offset(page.left + 5, page.center.dy),
      const Offset(0, 110),
    );
    await tester.pumpAndSettle();
    expect(supplement.focusNode!.hasFocus, isTrue);
    expect(supplement.controller!.text, text);
  });

  testWidgets(
    'rule update shows pending state and retains the operation area',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 700);
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({});
      final fixture = SyntheticAccountApi();
      addTearDown(fixture.api.close);
      final reply = Completer<void>();
      fixture.beforeResponse = (_) => reply.future;
      fixture.data = {
        'status': 'READY',
        'draft': {'rules': '$_ruleText\n保持语气自然', 'opening': _skill.opening},
      };
      await tester.pumpWidget(
        MaterialApp(
          home: DiySkillEditorPage(
            repository: DiySkillRepository(fixture.api),
            draftKey: 'review-update',
            skill: _skill,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final update = find.byKey(const ValueKey('diy-update-rules'));
      expect(tester.widget<TextButton>(update).onPressed, isNull);
      await tester.tap(find.text('补充描述'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '保持语气自然');
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(update).onPressed, isNotNull);
      await tester.ensureVisible(update);
      await tester.tap(update);
      await tester.pump();
      expect(tester.widget<TextButton>(update).onPressed, isNull);
      expect(
        tester.widgetList<TextField>(find.byType(TextField)),
        everyElement(
          isA<TextField>().having((field) => field.readOnly, 'locked', true),
        ),
      );
      expect(
        find.descendant(of: update, matching: find.text('正在修改…')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: update,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      reply.complete();
      await tester.pumpAndSettle();
      expect(find.text('已将补充内容整理到对应规则中。'), findsOneWidget);
      expect(update.hitTestable(), findsOneWidget);
      expect(tester.widget<TextButton>(update).onPressed, isNull);
      expect(fixture.requests, hasLength(1));
    },
  );

  testWidgets(
    'long rules keep fixed save reachable with keyboard and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({});
      final fixture = SyntheticAccountApi();
      addTearDown(fixture.api.close);
      final longSkill = DiySkill(
        id: _skill.id,
        version: _skill.version,
        name: _skill.name,
        rules: '$_ruleText${'这是用于核对长规则的测试段落。' * 85}',
        opening: _skill.opening,
        automaticOpening: true,
        showOnHome: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: DiySkillEditorPage(
            repository: DiySkillRepository(fixture.api),
            draftKey: 'long-rules',
            skill: longSkill,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_skill.opening), findsOneWidget);
      final scrollView = find.byKey(const ValueKey(true));
      final page = tester
          .state<ScrollableState>(
            find
                .descendant(of: scrollView, matching: find.byType(Scrollable))
                .first,
          )
          .position;
      final dragStart =
          tester.getRect(scrollView).bottomCenter - const Offset(0, 36);
      await tester.dragFrom(dragStart, const Offset(0, -130));
      await tester.pumpAndSettle();
      expect(page.pixels, greaterThan(0));

      final edit = find.text('直接修改');
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      final rulesField = find.byType(TextField).at(1);
      final ruleInput = tester.widget<TextField>(rulesField);
      final ruleScroll = tester.state<ScrollableState>(
        find.descendant(of: rulesField, matching: find.byType(Scrollable)),
      );
      expect(ruleScroll.position.maxScrollExtent, 0);
      expect(tester.getRect(rulesField).contains(dragStart), isTrue);
      final editingOffset = page.pixels;
      await tester.dragFrom(dragStart, const Offset(0, -130));
      await tester.pumpAndSettle();
      expect(page.pixels, greaterThan(editingOffset));
      expect(ruleInput.focusNode!.hasFocus, isTrue);

      final supplement = find.text('补充描述');
      await tester.ensureVisible(supplement);
      await tester.tap(supplement);
      tester.view.viewInsets = const FakeViewPadding(bottom: 235);
      await tester.pumpAndSettle();
      final field = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == '例如：语气自然一点，对方拒绝就结束。',
      );
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(find.text('保存 Skill').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('contact preparation freezes version, phone and batch mode', () async {
    final fixture = SyntheticAccountApi();
    addTearDown(fixture.api.close);
    fixture.data = {
      'sessionId': 'diy-test-session',
      'mode': 'BATCH',
      'version': 3,
      'opening': '本次要联系谁？',
    };
    final repository = DiySkillRepository(fixture.api);
    final prepared = await repository.prepare(
      _skill.card,
      entry: 'CONTACT',
      contactName: '甲',
      contactPhone: '13800000001',
      operation: 'start-test',
    );
    expect(prepared.sessionId, 'diy-test-session');
    final request = fixture.requests.single;
    expect(request.path, endsWith('/api/agent/diy-skills/prepare-task'));
    expect(request.data, {
      'skillId': 'skill-test',
      'version': 3,
      'entry': 'CONTACT',
      'contactName': '甲',
      'contactPhone': '13800000001',
      'operationId': 'start-test',
    });
    fixture.data = {'sessionId': 'wrong', 'mode': 'SINGLE', 'version': 3};
    await expectLater(
      repository.prepare(_skill.card, entry: 'HOME'),
      throwsFormatException,
    );
  });

  testWidgets('late rule generation preserves a newer user description', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final fixture = SyntheticAccountApi();
    addTearDown(fixture.api.close);
    final reply = Completer<void>();
    fixture.beforeResponse = (_) => reply.future;
    fixture.data = {
      'status': 'READY',
      'draft': {'name': '看房邀约', 'rules': _ruleText, 'opening': '本次要联系谁？'},
    };
    await tester.pumpWidget(
      MaterialApp(
        home: DiySkillEditorPage(
          repository: DiySkillRepository(fixture.api),
          draftKey: 'local-test',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('生成规则'));
    await tester.pump();
    expect(find.text('正在整理规则…'), findsOneWidget);
    final description = tester.widget<TextField>(find.byType(TextField).first);
    expect(description.readOnly, isTrue);
    // A queued edit from before the lock must still invalidate the old response.
    description.controller!.text = '改为仅线上看房，不承诺优惠';
    description.onChanged!('改为仅线上看房，不承诺优惠');
    await tester.pump();
    expect(find.text('13 / 1000'), findsOneWidget);
    reply.complete();
    await tester.pumpAndSettle();
    expect(find.text('改为仅线上看房，不承诺优惠'), findsOneWidget);
    expect(find.text('Skill 规则'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
