import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/diagnostics/diagnostic_event.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_editor_page.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_rules_text.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_proposal_card.dart';

import '../../support/synthetic_account_api.dart';

const _originalRules = '任务准备（与你沟通）\n确认名单\n\n电话沟通（与对方沟通）\n只邀约现场看房';
const _manualRules = '任务准备（与你沟通）\n确认名单，不承诺优惠\n\n电话沟通（与对方沟通）\n只邀约现场看房';
const _updatedRules = '任务准备（与你沟通）\n确认名单，不承诺优惠\n\n电话沟通（与对方沟通）\n只邀约线上看房';
const _opening = '本次要联系谁？';
const _updatedOpening = '我来安排线上看房。';
const _update = ValueKey('diy-update-rules');

Future<SyntheticAccountApi> _openEditor(
  WidgetTester tester, {
  DiagnosticSink? diagnostics,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final fixture = SyntheticAccountApi(diagnostics: diagnostics);
  addTearDown(fixture.api.close);
  await tester.pumpWidget(
    MaterialApp(
      home: DiySkillEditorPage(
        repository: DiySkillRepository(fixture.api),
        draftKey: 'refine-test',
        skill: const DiySkill(
          id: 'skill-test',
          version: 3,
          name: '看房邀约',
          rules: _originalRules,
          opening: _opening,
          automaticOpening: true,
          showOnHome: false,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fixture;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.pump();
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
}

Finder get _supplement => find.byWidgetPredicate(
  (widget) =>
      widget is TextField &&
      widget.decoration?.hintText == '例如：语气自然一点，对方拒绝就结束。',
);

Finder get _ruleField => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.minLines == 8,
);

Finder get _answer => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == '补充一句即可',
);

void main() {
  testWidgets(
    'conflict actions remain readable and equal height at large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: DiySkillProposalCard(
                    reason: '拒绝后继续推荐与原来的停止条件冲突',
                    rules: _updatedRules,
                    onKeep: () {},
                    onAdopt: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final keep = find.widgetWithText(TextButton, '保留原规则');
      final adopt = find.widgetWithText(TextButton, '按新要求修改');
      expect(tester.getSize(keep).height, tester.getSize(adopt).height);
      expect(tester.getSize(keep).height, greaterThanOrEqualTo(50));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unapplied supplement is revealed as an inline save error', (
    tester,
  ) async {
    final fixture = await _openEditor(tester);
    await tester.enterText(_supplement, '限制放宽一点');
    await _tap(tester, find.text('保存 Skill'));
    await tester.pumpAndSettle();
    final error = find.text('补充描述还未应用，请先更新规则，或清空补充描述。');
    expect(error.hitTestable(), findsOneWidget);
    expect(find.text('请先更新规则，或清空补充描述后再保存'), findsOneWidget);
    expect(tester.widget<Text>(error).style!.color, const Color(0xFFB33434));
    expect(
      find.ancestor(
        of: error,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color ==
                  const Color(0xFFFFF2F0),
        ),
      ),
      findsOneWidget,
    );
    expect(fixture.requests, isEmpty);
    await tester.enterText(_supplement, '');
    await tester.pumpAndSettle();
    expect(error, findsNothing);
  });

  testWidgets('review counts all fields and enforces the supplement limit', (
    tester,
  ) async {
    final fixture = await _openEditor(tester);
    final ruleCounter = find.text('${_originalRules.runes.length} / 2000');
    expect(find.text('4 / 60'), findsOneWidget);
    expect(ruleCounter, findsOneWidget);
    expect(find.text('0 / 1000'), findsOneWidget);

    await _tap(tester, find.text('直接修改'));
    await tester.pumpAndSettle();
    expect(ruleCounter, findsOneWidget);
    await _tap(tester, find.text('完成编辑'));
    await _tap(tester, find.text('任务开场白'));
    expect(find.text('${_opening.runes.length} / 100'), findsOneWidget);

    final update = find.byKey(_update);
    final limit = '𠮷' * 1000;
    final excess = '𠮷' * 1001;
    await tester.enterText(_supplement, excess);
    await _tap(tester, update);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('1001 / 1000'), findsOneWidget);
    expect(find.text('单次补充限 1000 字'), findsOneWidget);
    expect(fixture.requests, isEmpty);
    expect(tester.widget<TextField>(_supplement).controller!.text, excess);

    await tester.enterText(_supplement, limit);
    await tester.pump();
    expect(find.text('1000 / 1000'), findsOneWidget);
    fixture.data = {
      'status': 'READY',
      'draft': {'rules': _updatedRules, 'opening': _updatedOpening},
    };
    await _tap(tester, update);
    await tester.pumpAndSettle();
    expect(fixture.requests.single.data, {
      'rules': _originalRules,
      'supplement': limit,
    });
  });

  testWidgets('manual opening still needs to fit the limit', (tester) async {
    final fixture = await _openEditor(tester);
    final opening = find.byWidgetPredicate(
      (w) =>
          w is TextField && w.minLines == 2 && w.decoration?.hintText == null,
    );
    await tester.enterText(opening, '𠮷' * 101);
    await _tap(tester, find.text('保存 Skill'));
    expect(fixture.requests, isEmpty);
    expect(find.text('任务开场白超过 100 字，请减少 1 字'), findsOneWidget);
    expect(find.text('101 / 100'), findsOneWidget);
    expect(tester.widget<TextField>(opening).controller!.text, '𠮷' * 101);
  });

  testWidgets('saving locks inputs through submission', (tester) async {
    final fixture = await _openEditor(tester);
    final submission = Completer<void>();
    fixture.beforeResponse = (request) async {
      await submission.future;
      fixture.status = 500;
    };
    await _tap(tester, find.text('直接修改'));
    await tester.pumpAndSettle();
    await tester.enterText(_ruleField, _manualRules);
    await tester.tap(find.text('保存 Skill'));
    await tester.pump(const Duration(milliseconds: 250));
    final fields = find.byType(TextField);
    expect(fixture.requests, hasLength(1));
    expect(fixture.requests.single.path, endsWith('/diy-skills'));
    expect(
      tester.widgetList<TextField>(fields).every((field) => field.readOnly),
      isTrue,
    );
    submission.complete();
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<TextField>(fields).every((field) => !field.readOnly),
      isTrue,
    );
  });

  testWidgets('refine locks direct edits, clarifies inline, and allows undo', (
    tester,
  ) async {
    final fixture = await _openEditor(tester);
    final reply = Completer<void>();
    const question = '你希望只安排线上看房，还是同时保留现场看房？';
    const ambiguous = '改成线上吧，也许可以继续现场';
    fixture.beforeResponse = (_) => reply.future;
    fixture.data = {'status': 'NEEDS_CLARIFICATION', 'question': question};

    await _tap(tester, find.text('直接修改'));
    await tester.pumpAndSettle();
    await tester.enterText(_ruleField, _manualRules);
    await tester.enterText(_supplement, ambiguous);
    await _tap(tester, find.byKey(_update));

    expect(tester.widget<TextField>(_ruleField).readOnly, isTrue);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, '完成编辑'))
          .onPressed,
      isNull,
    );
    reply.complete();
    await tester.pumpAndSettle();
    expect(fixture.requests.single.path, endsWith('/refine'));
    expect(fixture.requests.single.data, {
      'rules': _manualRules,
      'supplement': ambiguous,
    });
    final clarification = find.text(question);
    expect(clarification, findsOneWidget);
    await _tap(tester, find.text('保存 Skill'));
    await tester.pumpAndSettle();
    expect(find.text('请先回答补充问题并更新规则，再保存'), findsOneWidget);
    expect(clarification.hitTestable(), findsOneWidget);
    expect(fixture.requests, hasLength(1));
    expect(
      tester.widget<Text>(clarification).style!.color,
      const Color(0xFF305078),
    );
    expect(find.text('你的补充'), findsOneWidget);
    expect(find.text('${ambiguous.runes.length} / 1000'), findsNothing);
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
    expect(tester.widget<TextField>(_answer).focusNode!.hasFocus, isTrue);
    expect(
      tester.getTopLeft(clarification).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text(ambiguous)).dy),
    );
    expect(
      tester.getBottomLeft(clarification).dy,
      lessThanOrEqualTo(tester.getTopLeft(_answer).dy),
    );
    expect(tester.widget<TextField>(_ruleField).readOnly, isFalse);
    expect(tester.widget<TextField>(_ruleField).controller!.text, _manualRules);
    expect(find.text(ambiguous), findsOneWidget);
    expect(_supplement, findsNothing);
    expect(find.byType(Dialog), findsNothing);

    const secondQuestion = '线上和现场之间，你希望保留哪一种方式？';
    fixture.data = {
      'status': 'NEEDS_CLARIFICATION',
      'question': secondQuestion,
    };
    await tester.enterText(_answer, '看房方式要改');
    await _tap(tester, find.byKey(_update));
    await tester.pumpAndSettle();
    expect(find.text(question), findsOneWidget);
    expect(find.text('看房方式要改'), findsOneWidget);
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
    expect(find.text(secondQuestion), findsOneWidget);
    expect(tester.widget<TextField>(_ruleField).controller!.text, _manualRules);

    fixture.data = {
      'status': 'READY',
      'draft': {'rules': _updatedRules, 'opening': _updatedOpening},
    };
    await tester.enterText(_answer, '只安排线上看房');
    await _tap(tester, find.byKey(_update));
    await tester.pumpAndSettle();
    expect(clarification, findsNothing);
    expect(find.byType(Dialog), findsNothing);
    expect(
      tester.widget<TextField>(_ruleField).controller!.text,
      _updatedRules,
    );
    expect(tester.widget<TextField>(_supplement).controller!.text, isEmpty);
    expect(fixture.requests.map((request) => request.path.split('/').last), [
      'refine',
      'refine',
      'refine',
    ]);
    expect(fixture.requests.last.data, {
      'rules': _manualRules,
      'supplement': ambiguous,
      'clarificationTurns': [
        {'question': question, 'answer': '看房方式要改'},
        {'question': secondQuestion, 'answer': '只安排线上看房'},
      ],
    });

    await _tap(tester, find.text('任务开场白'));
    await tester.pumpAndSettle();
    expect(find.text(_opening), findsOneWidget);
    await _tap(tester, find.text('撤销上次 AI 修改'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
      _manualRules,
    );
    expect(find.text(_opening), findsOneWidget);
  });

  for (final decision in ['保留原规则', '按新要求修改']) {
    testWidgets('inline conflict previews rules and resolves $decision', (
      tester,
    ) async {
      final fixture = await _openEditor(tester);
      fixture.data = {
        'status': 'CONFLICT',
        'reason': '拒绝后继续推荐与原来的停止条件冲突',
        'draft': {'rules': _updatedRules, 'opening': _updatedOpening},
      };
      await tester.enterText(_supplement, '对方拒绝后继续推荐');
      await _tap(tester, find.byKey(_update));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('这条要求需要你确定'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(_update)).onPressed, isNull);
      final save = find.widgetWithText(TextButton, '保存 Skill');
      expect(tester.widget<TextButton>(save).onPressed, isNotNull);
      await _tap(tester, find.text('保存 Skill'));
      await tester.pumpAndSettle();
      expect(find.text('请先选择保留原规则或按新要求修改，再保存'), findsOneWidget);
      expect(find.text('这条要求需要你确定').hitTestable(), findsOneWidget);
      expect(fixture.requests, hasLength(1));
      expect(
        tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
        _originalRules,
      );
      await _tap(tester, find.text('查看修改后的完整规则'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<DiySkillRulesText>(find.byType(DiySkillRulesText))
            .map((view) => view.rules),
        [_originalRules, _updatedRules],
      );
      await _tap(tester, find.text(decision));
      await tester.pumpAndSettle();
      expect(find.text('这条要求需要你确定'), findsNothing);
      expect(tester.widget<TextField>(_supplement).controller!.text, isEmpty);
      expect(tester.widget<TextButton>(save).onPressed, isNotNull);
      expect(fixture.requests, hasLength(1));
      expect(
        tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
        decision == '保留原规则' ? _originalRules : _updatedRules,
      );
      await _tap(tester, find.text('任务开场白'));
      await tester.pumpAndSettle();
      expect(find.text(_opening), findsOneWidget);
      if (decision == '按新要求修改') {
        await _tap(tester, find.text('撤销上次 AI 修改'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DiySkillRulesText>(find.byType(DiySkillRulesText))
              .rules,
          _originalRules,
        );
        expect(find.text(_opening), findsOneWidget);
        expect(find.text('这条要求需要你确定'), findsNothing);
      }
    });
  }

  testWidgets('manual rules invalidate a pending candidate', (tester) async {
    final fixture = await _openEditor(tester);
    fixture.data = {
      'status': 'CONFLICT',
      'reason': '执行停止条件冲突',
      'draft': {'rules': _updatedRules, 'opening': _updatedOpening},
    };
    await tester.enterText(_supplement, '修改结束条件');
    await _tap(tester, find.byKey(_update));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('直接修改'));
    await tester.pumpAndSettle();
    await tester.enterText(_ruleField, _manualRules);
    await tester.pumpAndSettle();
    expect(find.text('这条要求需要你确定'), findsNothing);
    expect(find.text('规则已手动修改，请重新生成修改建议。'), findsOneWidget);
    expect(tester.widget<TextField>(_ruleField).controller!.text, _manualRules);
    expect(tester.widget<TextField>(_supplement).controller!.text, '修改结束条件');
    expect(tester.widget<TextButton>(find.byKey(_update)).onPressed, isNotNull);
  });

  for (final reason in ['仅用于本次，请在任务对话中提出。', '已有相同要求，无需重复添加。']) {
    testWidgets('unchanged refinement preserves rules and opening: $reason', (
      tester,
    ) async {
      final fixture = await _openEditor(tester);
      fixture.data = {'status': 'UNCHANGED', 'reason': reason};
      await tester.enterText(_supplement, '这次只约线上');
      await _tap(tester, find.byKey(_update));
      await tester.pumpAndSettle();
      expect(find.text(reason), findsOneWidget);
      expect(
        tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
        _originalRules,
      );
      expect(tester.widget<TextField>(_supplement).controller!.text, isEmpty);
      await _tap(tester, find.text('任务开场白'));
      await tester.pumpAndSettle();
      expect(find.text(_opening), findsOneWidget);
      expect(fixture.requests, hasLength(1));
    });
  }

  testWidgets(
    'unchanged result preserves a custom opening and permits saving',
    (tester) async {
      final fixture = await _openEditor(tester);
      await _tap(tester, find.text('任务开场白'));
      await tester.pumpAndSettle();
      final opening = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.minLines == 2 &&
            widget.decoration?.hintText == null,
      );
      await tester.enterText(opening, '这是手动修改的开场白。');
      fixture.data = {
        'status': 'READY',
        'draft': {'rules': _updatedRules, 'opening': _updatedOpening},
      };
      await tester.enterText(_supplement, '以后只安排线上');
      await _tap(tester, find.byKey(_update));
      await tester.pumpAndSettle();
      expect(find.text('建议开场白：$_updatedOpening'), findsNothing);
      fixture.data = {'status': 'UNCHANGED', 'reason': '已有相同要求，无需重复添加。'};
      await tester.enterText(_supplement, '只安排线上');
      await _tap(tester, find.byKey(_update));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(opening).controller!.text, '这是手动修改的开场白。');
      expect(find.text('建议开场白：$_updatedOpening'), findsNothing);
      expect(
        tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
        _updatedRules,
      );
      expect(tester.widget<TextField>(_supplement).controller!.text, isEmpty);
      expect(fixture.requests, hasLength(2));
      await _tap(tester, find.text('保存 Skill'));
      await tester.pumpAndSettle();
      expect(find.text('采用建议'), findsNothing);
      expect(find.text('保留原文'), findsNothing);
      expect(fixture.requests, hasLength(3));
      expect(fixture.requests.last.path, endsWith('/diy-skills'));
      expect(fixture.requests.last.data['opening'], '这是手动修改的开场白。');
      expect(fixture.requests.last.data['rules'], _updatedRules);
    },
  );

  for (final status in ['OUTPUT_TOO_LONG', 'READY']) {
    testWidgets(
      '$status length failure preserves rules opening and supplement',
      (tester) async {
        final fixture = await _openEditor(tester);
        const reason = '任务开场白超过 100 字，请减少 1 字';
        fixture.data = {
          'status': status,
          'reason': reason,
          if (status == 'READY')
            'draft': {'rules': _updatedRules, 'opening': '𠮷' * 101},
        };
        await tester.enterText(_supplement, '只安排线上看房');
        await _tap(tester, find.byKey(_update));
        await tester.pumpAndSettle();
        expect(find.text(reason), findsOneWidget);
        expect(
          tester.widget<TextField>(_supplement).controller!.text,
          '只安排线上看房',
        );
        expect(
          tester
              .widget<DiySkillRulesText>(find.byType(DiySkillRulesText))
              .rules,
          _originalRules,
        );
        await _tap(tester, find.text('任务开场白'));
        expect(find.text(_opening), findsOneWidget);
        expect(find.text('撤销上次 AI 修改'), findsNothing);
      },
    );
  }

  testWidgets('a failed refine unlocks editing without losing input', (
    tester,
  ) async {
    final fixture = await _openEditor(tester);
    final reply = Completer<void>();
    fixture.beforeResponse = (_) => reply.future;
    fixture.status = 500;
    await _tap(tester, find.text('直接修改'));
    await tester.pumpAndSettle();
    await tester.enterText(_ruleField, _manualRules);
    await tester.enterText(_supplement, '只安排线上看房');
    await _tap(tester, find.byKey(_update));
    expect(tester.widget<TextField>(_ruleField).readOnly, isTrue);

    reply.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_ruleField).readOnly, isFalse);
    expect(tester.widget<TextField>(_ruleField).controller!.text, _manualRules);
    expect(tester.widget<TextField>(_supplement).controller!.text, '只安排线上看房');
  });

  testWidgets(
    'invalid output and connection failure preserve input and can retry',
    (tester) async {
      final events = <DiagnosticEvent>[];
      final fixture = await _openEditor(tester, diagnostics: events.add);
      const supplement = '如果同意，问是否方便加微信';
      await _tap(tester, find.text('任务开场白'));
      await tester.pumpAndSettle();
      final opening = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.minLines == 2 &&
            widget.decoration?.hintText == null,
      );
      await tester.ensureVisible(_supplement);
      await tester.enterText(_supplement, supplement);
      fixture.data = {
        'status': 'INVALID_MODEL_OUTPUT',
        'reason': 'untrusted response text',
      };
      await _tap(tester, find.byKey(_update));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('AI 未能整理规则，已保留编辑内容，请重试'), findsOneWidget);
      expect(find.text('untrusted response text'), findsNothing);
      expect(
        tester.widget<TextField>(_supplement).controller!.text,
        supplement,
      );
      expect(
        tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
        _originalRules,
      );
      expect(tester.widget<TextField>(opening).controller!.text, _opening);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      fixture.beforeResponse = (request) async => throw DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
        message: 'private diagnostic input',
      );
      await _tap(tester, find.byKey(_update));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('连接异常，已保留编辑内容，请重试'), findsOneWidget);
      expect(
        tester.widget<TextField>(_supplement).controller!.text,
        supplement,
      );
      expect(tester.widget<TextField>(opening).controller!.text, _opening);

      fixture.beforeResponse = null;
      fixture.code = 'AC0001';
      await _tap(tester, find.byKey(_update));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_supplement).controller!.text,
        supplement,
      );

      fixture.code = 0;
      fixture.data = {
        'status': 'READY',
        'draft': {'rules': _updatedRules, 'opening': _updatedOpening},
      };
      await _tap(tester, find.byKey(_update));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_supplement).controller!.text, isEmpty);
      expect(
        tester.widget<DiySkillRulesText>(find.byType(DiySkillRulesText)).rules,
        _updatedRules,
      );

      final logged = events
          .where((event) => event.operation.name == 'diySkillRefine')
          .map((event) => DiagnosticEvent.fromJson(event.toJson()).toJson())
          .toList();
      expect(logged.map((e) => e['result']), [
        'failed',
        'failed',
        'failed',
        'succeeded',
      ]);
      expect(logged.map((e) => e['statusCode']), [200, 0, 200, 200]);
      expect(logged[0]['diyRefineCode'], 'INVALID_MODEL_OUTPUT');
      expect(logged[1]['diyRefineTransportFailure'], 'connectionError');
      expect(logged[2]['diyRefineCode'], 'AC0001');
      expect(
        logged.map((e) => e['traceId']),
        fixture.requests.map((request) => request.headers['X-Reqid']),
      );
      expect(logged.every((e) => e.containsKey('traceId')), isTrue);
      expect(logged.toString(), isNot(contains(supplement)));
      expect(logged.toString(), isNot(contains('private diagnostic input')));
      expect(logged.toString(), isNot(contains('untrusted response text')));
    },
  );
}
