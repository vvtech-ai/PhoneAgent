import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_draft_storage.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_editor_page.dart';

import '../../support/synthetic_account_api.dart';

const _rules = '任务准备（与你沟通）\n确认时间\n\n电话沟通（与对方沟通）\n通知参会人';
const _newRules = '任务准备（与你沟通）\n确认线上会议时间\n\n电话沟通（与对方沟通）\n通知参会人线上参会';
const _skill = DiySkill(
  id: 'meeting',
  version: 2,
  name: '会议通知',
  rules: _rules,
  opening: '需要通知谁？',
  automaticOpening: true,
  showOnHome: false,
);

Future<SyntheticAccountApi> _open(
  WidgetTester tester, {
  DiySkill? skill = _skill,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  FlutterSecureStorage.setMockInitialValues({});
  final api = SyntheticAccountApi();
  addTearDown(api.api.close);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            child: const Text('打开'),
            onPressed: () => Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => DiySkillEditorPage(
                  repository: DiySkillRepository(api.api),
                  draftKey: 'checkpoint-test',
                  skill: skill,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, '打开');
  return api;
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _supplement(WidgetTester tester) async {
  final field = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == '例如：语气自然一点，对方拒绝就结束。',
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, '改为线上开会');
  await tester.pump();
}

Future<void> _back(
  WidgetTester tester, {
  bool system = false,
  bool pending = false,
}) async {
  if (system) {
    await tester.binding.handlePopRoute();
  } else {
    await tester.tap(find.byTooltip('返回'));
  }
  if (pending) {
    await tester.pump(const Duration(milliseconds: 350));
  } else {
    await tester.pumpAndSettle();
  }
}

void main() {
  for (final status in ['NEEDS_CLARIFICATION', 'CONFLICT']) {
    testWidgets('exit saves complete version while $status is pending', (
      tester,
    ) async {
      final api = await _open(tester);
      api.data = status == 'CONFLICT'
          ? {
              'status': status,
              'reason': '现场改为线上',
              'draft': {'rules': _newRules, 'opening': '请提供线上会议时间'},
            }
          : {'status': status, 'question': '线上会议几点开始？'};
      await _supplement(tester);
      await _tap(tester, '更新规则');
      await _back(tester, system: status == 'NEEDS_CLARIFICATION');
      expect(find.text('保存修改？'), findsOneWidget);
      api.data = {};
      await _tap(tester, '保存修改');
      expect(find.text('打开'), findsOneWidget);
      final saved = api.requests.last;
      expect(saved.path, endsWith('/diy-skills'));
      expect(saved.data['rules'], _rules);
      expect(saved.data['opening'], _skill.opening);
      expect(saved.data['baseVersion'], 2);
    });
  }

  testWidgets(
    'first clarification retains description without unanswered question',
    (tester) async {
      final api = await _open(tester, skill: null);
      final description = tester
          .widget<TextField>(find.byType(TextField).first)
          .controller!
          .text;
      api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '要通知谁？'};
      await _tap(tester, '生成规则');
      await _back(tester);
      await _tap(tester, '保留草稿');
      final draft = jsonDecode(
        (await diySkillDraftStorage.read(key: 'checkpoint-test'))!,
      ) as Map;
      expect(draft['description'], description);
      expect(draft['question'], isEmpty);
      expect(draft['proposal'], isNull);
      expect(api.requests, hasLength(1));
    },
  );

  testWidgets(
    'return during request keeps snapshot and ignores late response',
    (tester) async {
      final api = await _open(tester);
      final pending = Completer<void>();
      api.beforeResponse = (request) =>
          request.path.endsWith('/refine') ? pending.future : Future.value();
      api.data = {
        'status': 'READY',
        'draft': {'rules': _newRules, 'opening': '新的开场'},
      };
      await _supplement(tester);
      final update = find.byKey(const ValueKey('diy-update-rules'));
      await tester.ensureVisible(update);
      await tester.tap(update);
      await tester.pump();
      await _back(tester, pending: true);
      expect(find.text('保存修改？'), findsOneWidget);
      api.data = {};
      await _tap(tester, '保存修改');
      expect(find.text('打开'), findsOneWidget);
      pending.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(api.requests.last.data['rules'], _rules);
    },
  );
  testWidgets(
    'exit keeps the latest completed refinement, not the initial Skill',
    (tester) async {
      final api = await _open(tester);
      api.data = {
        'status': 'READY',
        'draft': {'rules': _newRules, 'opening': '请提供线上会议时间'},
      };
      await _supplement(tester);
      await _tap(tester, '更新规则');
      api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '是否邀请其他人？'};
      await _supplement(tester);
      await _tap(tester, '更新规则');
      await _back(tester);
      api.data = {};
      await _tap(tester, '保存修改');
      expect(find.text('打开'), findsOneWidget);
      expect(api.requests.last.data['rules'], _newRules);
      expect(api.requests.last.data['opening'], _skill.opening);
    },
  );

  testWidgets('refinement saves latest rules with the custom opening', (
    tester,
  ) async {
    final api = await _open(
      tester,
      skill: const DiySkill(
        id: 'meeting',
        version: 2,
        name: '会议通知',
        rules: _rules,
        opening: '这是我自己写的开场',
        automaticOpening: false,
        showOnHome: false,
      ),
    );
    api.data = {
      'status': 'READY',
      'draft': {'rules': _newRules, 'opening': '请提供线上会议时间'},
    };
    await _supplement(tester);
    await _tap(tester, '更新规则');
    expect(find.text('采用建议'), findsNothing);
    await _back(tester);
    api.data = {};
    await _tap(tester, '保存修改');
    expect(find.text('打开'), findsOneWidget);
    expect(api.requests.last.data['rules'], _newRules);
    expect(api.requests.last.data['opening'], '这是我自己写的开场');
    expect(api.requests.last.data['automaticOpening'], isFalse);
  });

  testWidgets(
    'failed exit save preserves the pending editor and retries one operation',
    (tester) async {
      final api = await _open(tester);
      api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '线上会议几点开始？'};
      await _supplement(tester);
      await _tap(tester, '更新规则');
      await _back(tester);
      api.status = 500;
      await _tap(tester, '保存修改');
      expect(find.text('查看规则'), findsOneWidget);
      expect(find.text('线上会议几点开始？'), findsWidgets);
      final firstSave = Map<String, dynamic>.from(
        api.requests.last.data as Map,
      );
      await _back(tester);
      api.status = 200;
      api.data = {};
      await _tap(tester, '保存修改');
      expect(find.text('打开'), findsOneWidget);
      expect(api.requests.last.data, firstSave);
    },
  );

  testWidgets(
    'created complete version survives an unanswered refinement and draft restore',
    (tester) async {
      final api = await _open(tester, skill: null);
      api.data = {
        'status': 'READY',
        'draft': {
          'name': _skill.name,
          'rules': _newRules,
          'opening': '请提供线上会议时间',
        },
      };
      await _tap(tester, '生成规则');
      api.data = {
        'status': 'CONFLICT',
        'reason': '变更参会方式',
        'draft': {'rules': _rules, 'opening': _skill.opening},
      };
      await _supplement(tester);
      await _tap(tester, '更新规则');
      await _back(tester);
      await _tap(tester, '保留草稿');
      final draft = jsonDecode(
        (await diySkillDraftStorage.read(key: 'checkpoint-test'))!,
      ) as Map;
      expect(draft['rules'], _newRules);
      expect(draft['opening'], '请提供线上会议时间');
      expect(draft['proposal'], isNull);
      expect(draft['supplement'], isEmpty);
      expect(draft['lastSaveable']['rules'], _newRules);
      await _tap(tester, '打开');
      await _tap(tester, '继续编辑');
      expect(find.text('这条要求需要你确定'), findsNothing);
      expect(find.text('查看规则'), findsOneWidget);
    },
  );
  testWidgets(
    'first in-flight generation can retain a description before response',
    (tester) async {
      final api = await _open(tester, skill: null);
      final pending = Completer<void>();
      api.beforeResponse = (_) => pending.future;
      final description = tester
          .widget<TextField>(find.byType(TextField).first)
          .controller!
          .text;
      await tester.tap(find.text('生成规则'));
      await tester.pump();
      await _back(tester, system: true, pending: true);
      await tester.tap(find.text('保留草稿'));
      await tester.pumpAndSettle();
      expect(find.text('打开'), findsOneWidget);
      pending.complete();
      await tester.pumpAndSettle();
      final draft = jsonDecode(
        (await diySkillDraftStorage.read(key: 'checkpoint-test'))!,
      ) as Map;
      expect(draft['description'], description);
      expect(draft['reviewing'], isFalse);
      expect(draft['question'], isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'late refinement cannot unlock or interrupt an exit save in flight',
    (tester) async {
      final api = await _open(tester);
      final refinement = Completer<void>();
      final saving = Completer<void>();
      api.beforeResponse = (request) async {
        if (request.path.endsWith('/refine')) {
          await refinement.future;
          api.data = {
            'status': 'READY',
            'draft': {'rules': _newRules, 'opening': '新的开场'},
          };
        } else {
          await saving.future;
          api.data = {};
        }
      };
      await _supplement(tester);
      final update = find.byKey(const ValueKey('diy-update-rules'));
      await tester.ensureVisible(update);
      await tester.tap(update);
      await tester.pump();
      await _back(tester, pending: true);
      await tester.tap(find.text('保存修改'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(api.requests, hasLength(2));
      refinement.complete();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .every((w) => w.readOnly),
        isTrue,
      );
      await _back(tester, pending: true);
      expect(find.text('保存修改？'), findsNothing);
      expect(api.requests, hasLength(2));
      saving.complete();
      await tester.pumpAndSettle();
      expect(find.text('打开'), findsOneWidget);
      expect(api.requests.last.data['rules'], _rules);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'closing exit confirmation keeps the live request and applies its response',
    (tester) async {
      final api = await _open(tester);
      final pending = Completer<void>();
      api.beforeResponse = (_) => pending.future;
      api.data = {
        'status': 'READY',
        'draft': {'rules': _newRules, 'opening': '新的开场'},
      };
      await _supplement(tester);
      final update = find.byKey(const ValueKey('diy-update-rules'));
      await tester.ensureVisible(update);
      await tester.tap(update);
      await tester.pump();
      await _back(tester, pending: true);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pump(const Duration(milliseconds: 350));
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('查看规则'), findsOneWidget);
      expect(find.textContaining('已将补充内容整理到对应规则中'), findsOneWidget);
      expect(api.requests, hasLength(1));
    },
  );

  testWidgets(
    'undo restores the previous checkpoint before another pending update',
    (tester) async {
      final api = await _open(tester);
      api.data = {
        'status': 'READY',
        'draft': {'rules': _newRules, 'opening': '新的开场'},
      };
      await _supplement(tester);
      await _tap(tester, '更新规则');
      await _tap(tester, '撤销上次 AI 修改');
      api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '什么时候？'};
      await _supplement(tester);
      await _tap(tester, '更新规则');
      await _back(tester);
      api.data = {};
      await _tap(tester, '保存修改');
      expect(api.requests.last.data['rules'], _rules);
      expect(api.requests.last.data['opening'], _skill.opening);
    },
  );

  for (final automatic in [true, false]) {
    testWidgets('preserved opening becomes the next checkpoint: $automatic', (
      tester,
    ) async {
      final api = await _open(
        tester,
        skill: DiySkill(
          id: 'meeting',
          version: 2,
          name: '会议通知',
          rules: _rules,
          opening: '自定义开场',
          automaticOpening: automatic,
          showOnHome: false,
        ),
      );
      api.data = {
        'status': 'READY',
        'draft': {'rules': _newRules, 'opening': 'AI 开场'},
      };
      await _supplement(tester);
      await _tap(tester, '更新规则');
      expect(find.text('采用建议'), findsNothing);
      api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '什么时候？'};
      await _supplement(tester);
      await _tap(tester, '更新规则');
      await _back(tester);
      api.data = {};
      await _tap(tester, '保存修改');
      expect(api.requests.last.data['rules'], _newRules);
      expect(api.requests.last.data['opening'], '自定义开场');
    });
  }
}
