import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_editor_page.dart';

import '../../support/synthetic_account_api.dart';

void main() {
  for (final glyph in ['字', '𠮷']) {
    for (final length in [999, 1000, 1001]) {
      testWidgets('creation counts and submits $length code points of $glyph', (
        tester,
      ) async {
        FlutterSecureStorage.setMockInitialValues({});
        final api = SyntheticAccountApi();
        addTearDown(api.api.close);
        api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '这次联系谁？'};
        await tester.pumpWidget(
          MaterialApp(
            home: DiySkillEditorPage(
              repository: DiySkillRepository(api.api),
              draftKey: 'input-limit',
            ),
          ),
        );
        await tester.pumpAndSettle();
        final text = glyph * length;
        await tester.enterText(find.byType(TextField).first, text);
        await tester.pump();
        expect(find.text('$length / 1000'), findsOneWidget);
        await tester.tap(find.text('生成规则'));
        await tester.pumpAndSettle();
        if (length > 1000) {
          expect(api.requests, isEmpty);
          expect(find.text('需求描述最多 1000 字'), findsOneWidget);
          expect(
            tester
                .widget<TextField>(find.byType(TextField).first)
                .controller!
                .text,
            text,
          );
        } else {
          expect(api.requests.single.data['description'], text);
        }
      });
    }
  }

  for (final glyph in ['字', '𠮷']) {
    for (final length in [999, 1000, 1001]) {
      testWidgets(
        'refinement counts and submits $length code points of $glyph',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(390, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          FlutterSecureStorage.setMockInitialValues({});
          final api = SyntheticAccountApi();
          addTearDown(api.api.close);
          api.data = {'status': 'UNCHANGED', 'reason': '已有相同要求'};
          await tester.pumpWidget(
            MaterialApp(
              home: DiySkillEditorPage(
                repository: DiySkillRepository(api.api),
                draftKey: 'update-limit',
                skill: const DiySkill(
                  id: 'test',
                  version: 1,
                  name: '通知',
                  rules: '任务准备（与你沟通）\n确认名单\n\n电话沟通（与对方沟通）\n转达通知',
                  opening: '通知谁？',
                  automaticOpening: true,
                  showOnHome: false,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final field = find.byWidgetPredicate(
            (widget) =>
                widget is TextField &&
                widget.decoration?.hintText == '例如：语气自然一点，对方拒绝就结束。',
          );
          final text = glyph * length;
          await tester.enterText(field, text);
          await tester.pump();
          expect(find.text('$length / 1000'), findsOneWidget);
          final update = find.byKey(const ValueKey('diy-update-rules'));
          await tester.ensureVisible(update);
          await tester.tap(update);
          await tester.pumpAndSettle();
          if (length > 1000) {
            expect(api.requests, isEmpty);
            expect(find.text('单次补充限 1000 字'), findsOneWidget);
            expect(tester.widget<TextField>(field).controller!.text, text);
          } else {
            expect(api.requests.single.data['supplement'], text);
          }
        },
      );
    }
  }

  testWidgets('old draft retains excess text and uses the new counter', (
    tester,
  ) async {
    final text = '𠮷' * 1001;
    FlutterSecureStorage.setMockInitialValues({
      'old-input-draft': jsonEncode({'description': text}),
    });
    final api = SyntheticAccountApi();
    addTearDown(api.api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DiySkillEditorPage(
          repository: DiySkillRepository(api.api),
          draftKey: 'old-input-draft',
          resumeDraft: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1001 / 1000'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      text,
    );
    await tester.tap(find.text('生成规则'));
    await tester.pumpAndSettle();
    expect(api.requests, isEmpty);
    expect(find.text('需求描述最多 1000 字'), findsOneWidget);
  });

  testWidgets(
    'old pending clarification allows shortening the original request',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'old-pending-draft': jsonEncode({
          'description': '𠮷' * 1001,
          'question': '希望怎么联系？',
          'answer': '电话通知',
        }),
      });
      final api = SyntheticAccountApi();
      addTearDown(api.api.close);
      api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '什么时候？'};
      await tester.pumpWidget(
        MaterialApp(
          home: DiySkillEditorPage(
            repository: DiySkillRepository(api.api),
            draftKey: 'old-pending-draft',
            resumeDraft: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1001 / 1000'), findsOneWidget);
      final description = find.byType(TextField).first;
      await tester.enterText(description, '𠮷' * 1000);
      await tester.pump();
      expect(find.text('1000 / 1000'), findsOneWidget);
      expect(find.text('电话通知'), findsOneWidget);
      await tester.tap(find.text('生成规则'));
      await tester.pumpAndSettle();
      expect(api.requests.single.data['description'], '𠮷' * 1000);
      expect(api.requests.single.data['clarification'], '电话通知');
    },
  );

  testWidgets(
    'generation clarification retains its separate 2000 point limit',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = SyntheticAccountApi();
      addTearDown(api.api.close);
      api.data = {'status': 'NEEDS_CLARIFICATION', 'question': '希望怎么联系？'};
      await tester.pumpWidget(
        MaterialApp(
          home: DiySkillEditorPage(
            repository: DiySkillRepository(api.api),
            draftKey: 'answer-limit',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('生成规则'));
      await tester.pumpAndSettle();
      final answer = '𠮷' * 1500;
      await tester.enterText(find.byType(TextField).first, answer);
      await tester.pump();
      await tester.tap(find.text('生成规则'));
      await tester.pumpAndSettle();
      expect(api.requests, hasLength(2));
      expect(api.requests.last.data['clarification'], answer);
    },
  );
}
