import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_editor_page.dart';

import '../../support/synthetic_account_api.dart';

String get rules =>
    '任务准备（与你沟通）\n确认名单\n\n电话沟通（与对方沟通）\n${'按本次已确认的内容通知对方。\n' * 55}';
final update = find.byKey(const ValueKey('diy-update-rules'));
Finder get supplement => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == '例如：语气自然一点，对方拒绝就结束。',
);
Finder get answer => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == '补充一句即可',
);

Future<SyntheticAccountApi> open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final api = SyntheticAccountApi();
  addTearDown(api.api.close);
  await tester.pumpWidget(
    MaterialApp(
      home: DiySkillEditorPage(
        repository: DiySkillRepository(api.api),
        draftKey: 'scroll-test',
        skill: DiySkill(
          id: 's',
          version: 1,
          name: '通知',
          rules: rules,
          opening: '这次通知谁？',
          automaticOpening: true,
          showOnHome: false,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(supplement);
  await tester.enterText(supplement, '加一句提醒');
  await tester.ensureVisible(update);
  await tester.pumpAndSettle();
  return api;
}

void main() {
  for (final result in ['READY', 'UNCHANGED']) {
    testWidgets('$result keeps the update area in view', (tester) async {
      final api = await open(tester);
      api.data = result == 'READY'
          ? {
              'status': result,
              'draft': {
                'rules': '$rules${'追加本次通知事项。\n' * 8}',
                'opening': '这次通知谁？',
              },
            }
          : {'status': result, 'reason': '已有同样要求'};
      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(update.hitTestable(), findsOneWidget);
      expect(supplement.hitTestable(), findsOneWidget);
      expect(find.text('查看更新后的规则'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final review in [false, true]) {
    testWidgets(
      'clarification remains actionable after keyboard resize: $review',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        FlutterSecureStorage.setMockInitialValues({});
        final api = SyntheticAccountApi();
        addTearDown(api.api.close);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.4)),
              child: child!,
            ),
            home: DiySkillEditorPage(
              repository: DiySkillRepository(api.api),
              draftKey: 'keyboard-test',
              skill: review
                  ? DiySkill(
                      id: 's',
                      version: 1,
                      name: '通知',
                      rules: rules,
                      opening: '这次通知谁？',
                      automaticOpening: true,
                      showOnHome: false,
                    )
                  : null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (review) {
          await tester.ensureVisible(supplement);
          await tester.enterText(supplement, '补上时间');
          await tester.pumpAndSettle();
          await tester.ensureVisible(update);
          await tester.pumpAndSettle();
        }
        for (final question in ['需要几点通知？', '是否需要确认收到？']) {
          api.data = {'status': 'NEEDS_CLARIFICATION', 'question': question};
          final submit = review ? update : find.text('生成规则');
          await tester.tap(submit);
          await tester.pumpAndSettle();
          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          await tester.pumpAndSettle();
          expect(find.text(question).hitTestable(), findsOneWidget);
          expect(answer.hitTestable(), findsOneWidget);
          expect(tester.widget<TextField>(answer).focusNode!.hasFocus, isTrue);
          expect(submit.hitTestable(), findsOneWidget);
          await tester.enterText(answer, '请按上午九点处理');
          tester.view.viewInsets = FakeViewPadding.zero;
          await tester.pumpAndSettle();
          await tester.ensureVisible(submit);
        }
        api.data = {
          'status': 'READY',
          'draft': {'name': '通知', 'rules': rules, 'opening': '这次通知谁？'},
        };
        await tester.tap(review ? update : find.text('生成规则'));
        await tester.pumpAndSettle();
        final scroll = tester
            .widget<SingleChildScrollView>(find.byKey(const ValueKey(true)))
            .controller!;
        if (review) {
          expect(update.hitTestable(), findsOneWidget);
        } else {
          expect(scroll.offset, 0);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'failure and keeping original rules preserve the operation area',
    (tester) async {
      final api = await open(tester);
      api.status = 500;
      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(update.hitTestable(), findsOneWidget);
      expect(tester.widget<TextField>(supplement).controller!.text, '加一句提醒');
      api.status = 200;
      api.data = {
        'status': 'CONFLICT',
        'reason': '需要确认时间',
        'draft': {'rules': rules, 'opening': '这次通知谁？'},
      };
      await tester.tap(update);
      await tester.pumpAndSettle();
      final keep = find.text('保留原规则');
      expect(keep.hitTestable(), findsOneWidget);
      expect(find.text('按新要求修改').hitTestable(), findsOneWidget);
      await tester.tap(keep);
      await tester.pumpAndSettle();
      expect(update.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('refinement preserves custom opening and operation position', (
    tester,
  ) async {
    final api = await open(tester);
    final disclosure = find.text('任务开场白');
    await tester.ensureVisible(disclosure);
    await tester.tap(disclosure);
    await tester.pumpAndSettle();
    final opening = find.byWidgetPredicate(
      (w) =>
          w is TextField && w.minLines == 2 && w.decoration?.hintText == null,
    );
    await tester.enterText(opening, '我的自定义开场');
    api.data = {
      'status': 'READY',
      'draft': {'rules': rules, 'opening': '新的开场建议'},
    };
    await tester.ensureVisible(update);
    await tester.tap(update);
    await tester.pumpAndSettle();
    expect(find.text('建议开场白：新的开场建议'), findsNothing);
    expect(find.text('采用建议'), findsNothing);
    expect(find.text('保留原文'), findsNothing);
    expect(update.hitTestable(), findsOneWidget);
    expect(tester.widget<TextField>(opening).controller!.text, '我的自定义开场');
    expect(tester.takeException(), isNull);
  });

  testWidgets('late clarification does not override user scrolling', (
    tester,
  ) async {
    final api = await open(tester);
    final done = Completer<void>();
    api.beforeResponse = (_) => done.future;
    api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '需要通知到几点？'};
    await tester.tap(update);
    await tester.pump();
    final page = find.byKey(const ValueKey(true));
    await tester.drag(page, const Offset(0, 420));
    await tester.pump(const Duration(milliseconds: 350));
    final controller = tester.widget<SingleChildScrollView>(page).controller;
    final before = controller?.offset;
    done.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(answer).focusNode!.hasFocus, isFalse);
    expect(controller, isNotNull);
    expect(controller!.offset, closeTo(before!, 1));
    expect(tester.takeException(), isNull);
  });
}
