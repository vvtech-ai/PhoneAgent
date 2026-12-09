import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/chat_clone_intro.dart';
import 'package:phone_agent/core/design/native_gradient_action.dart';

void main() {
  testWidgets(
    'demo introduction keeps waveform, three steps, native start and no import',
    (tester) async {
      var starts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ChatCloneIntro(onStart: () => starts++),
            ),
          ),
        ),
      );
      expect(find.text('PhoneAgent'), findsOneWidget);
      final title = tester.widget<Text>(
        find.byWidgetPredicate(
          (widget) => widget is Text && widget.textSpan != null,
        ),
      );
      expect(title.textSpan!.toPlainText(), '聊一会儿，\n留下你的声音。');
      expect(
        find.byKey(const ValueKey('chat-clone-intro-wave')),
        findsOneWidget,
      );
      expect(find.text('①'), findsOneWidget);
      expect(find.text('②'), findsOneWidget);
      expect(find.text('③'), findsOneWidget);
      expect(find.text('每题 5～60 秒'), findsOneWidget);
      expect(find.text('8 个问题'), findsNothing);
      expect(find.text('上传录音'), findsNothing);
      expect(find.byType(NativeGradientAction), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('chat-clone-start')),
      );
      await tester.tap(find.byKey(const ValueKey('chat-clone-start')));
      expect(starts, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'actual question count and retry fit narrow width and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ChatCloneIntro(
                questionCount: 12,
                retry: true,
                onStart: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('12 个问题'), findsOneWidget);
      await tester.ensureVisible(find.text('重新开始'));
      expect(tester.takeException(), isNull);
    },
  );
}
