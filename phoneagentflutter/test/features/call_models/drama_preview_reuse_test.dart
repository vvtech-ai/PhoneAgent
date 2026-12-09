import 'package:phone_agent/core/design/keyboard_dismiss_surface.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/native_confirmation_dialog.dart';
import 'package:phone_agent/features/call_models/presentation/pages/drama_voice_settings_page.dart';

import 'drama_voice_settings_test.dart' show Fixture;

void main() {
  test('unchanged successful preview replays bytes without synthesis, including after stop', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    await f.c.preview('你好');
    await f.c.preview('你好');
    await f.c.stopPreview();
    await f.c.preview('你好');
    expect(f.repo.previews, 1);
    expect(f.player.plays, 3);
  });
  test(
    'text, parameter edits, restore and reload invalidate preview',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.c.load();
      await f.c.preview('你好');
      await f.c.preview('你好 ');
      expect(f.repo.previews, 2);
      f.c.change('speed', 1.15);
      await f.c.preview('你好 ');
      f.c.change('volume', 1);
      await f.c.preview('你好 ');
      f.c.restore();
      await f.c.preview('你好 ');
      await f.c.load(discard: true);
      await f.c.preview('你好 ');
      expect(f.repo.previews, 6);
      f.c.textChanged();
      await f.c.preview('你好 ');
      expect(f.repo.previews, 7);
    },
  );
  test(
    'cancelled late synthesis and failed synthesis never populate cache',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.c.load();
      f.repo.pending = Completer<Uint8List>();
      final first = f.c.preview('你好');
      await Future<void>.delayed(Duration.zero);
      await f.c.stopPreview();
      f.repo.pending!.complete(Uint8List(50));
      await first;
      f.repo.pending = Completer<Uint8List>();
      final failed = f.c.preview('你好');
      await Future<void>.delayed(Duration.zero);
      f.repo.pending!.completeError(StateError('synthesis failed'));
      await failed;
      f.repo.pending = null;
      await f.c.preview('你好');
      await f.c.preview('你好');
      expect(f.repo.previews, 3);
      expect(f.player.plays, 2);
    },
  );
  test('cached replay still checks clone availability and owner', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    await f.c.preview('你好');
    f.available = Completer<bool>()..complete(false);
    await f.c.preview('你好');
    expect(f.repo.previews, 1);
    expect(f.player.plays, 1);
    expect(f.c.current, false);
    f.current = false;
    f.c.invalidate();
    await f.c.preview('你好');
    expect(f.player.plays, 1);
  });
  test(
    'saving refreshes the parameter revision and cannot reuse previous audio',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.c.load();
      f.c.change('speed', 1.15);
      await f.c.preview('你好');
      await f.c.save();
      await f.c.preview('你好');
      expect(f.repo.previews, 2);
    },
  );

  Future<Fixture> open(WidgetTester tester) async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => KeyboardDismissSurface(child: child!),
        home: DramaVoiceSettingsPage(controller: f.c),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(TextField),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.isVisible, true);
    return f;
  }

  testWidgets('scrolling the audition list preserves the keyboard', (
    tester,
  ) async {
    await open(tester);
    await tester.dragFrom(const Offset(8, 350), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, true);
    await tester.pumpWidget(const SizedBox());
  });
  for (final label in ['试听', '完成']) {
    testWidgets('$label keeps its own action and focus behavior', (
      tester,
    ) async {
      final f = await open(tester);
      if (label == '完成') {
        f.c.change('speed', 1.15);
        await tester.pump();
      }
      final action = label == '试听'
          ? find.byKey(const ValueKey('drama-preview'))
          : find.byKey(const ValueKey('drama-save'));
      if (label == '试听') {
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .jumpTo(0);
        await tester.pump();
      }
      expect(tester.testTextInput.isVisible, true);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, label == '试听');
      if (label == '试听') expect(f.repo.previews, 1);
      if (label == '完成') expect(f.repo.saves, 1);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'dirty back dismisses keyboard before confirmation; cancelled exit keeps draft',
    (tester) async {
      final f = await open(tester);
      f.c.change('speed', 1.15);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, false);
      expect(find.byType(NativeConfirmationDialog), findsOneWidget);
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();
      expect(f.c.pageDirty, true);
      expect(tester.testTextInput.isVisible, false);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'pushing another route dismisses old keyboard and does not reopen on return',
    (tester) async {
      await open(tester);
      final context = tester.element(find.byType(DramaVoiceSettingsPage));
      unawaited(
        Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const Scaffold(body: Text('其他路由'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, false);
      Navigator.of(tester.element(find.text('其他路由'))).pop();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, false);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'save success and operation failures use shared Toast without SnackBar',
    (tester) async {
      final f = await open(tester);
      f.c.change('speed', 1.15);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('drama-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('nativeNoticeSurface')), findsOneWidget);
      expect(find.text('克隆声音配置已保存'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await f.c.preview('');
      await tester.pumpAndSettle();
      final toast = find.byKey(const ValueKey('nativeNoticeSurface'));
      expect(toast, findsOneWidget);
      expect(
        find.descendant(of: toast, matching: find.text('请输入1～500字的试听文本')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(find.byKey(const ValueKey('nativeNoticeSurface')), findsNothing);
    },
  );
  testWidgets(
    'editing plain audition text keeps keyboard and replacing page releases it',
    (tester) async {
      await open(tester);
      expect(find.byType(ActionChip), findsNothing);
      await tester.enterText(find.byType(TextField), '我正在编辑试听');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '我正在编辑试听',
      );
      expect(tester.testTextInput.isVisible, true);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('其他页面'))),
      );
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, false);
    },
  );
}
