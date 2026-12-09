import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:phone_agent/features/contacts/domain/contact_records.dart';
import 'package:phone_agent/features/contacts/presentation/controller/contacts_controller.dart';
import 'package:phone_agent/features/contacts/presentation/pages/contact_detail_page.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_voice_press_feedback.dart';
import 'package:phone_agent/features/dialer/presentation/controller/dialer_controller.dart';
import 'package:phone_agent/features/dialer/presentation/pages/dialer_page.dart';
import 'package:phone_agent/features/memory/presentation/widgets/memory_frame.dart';

Widget app(Widget page, {DouBarEdge edge = DouBarEdge.trailing}) => MaterialApp(
  theme: ThemeData(platform: TargetPlatform.iOS),
  builder: (context, child) => DouLayoutScope(
    data: DouLayoutData(enabled: true, barEdge: edge),
    child: child!,
  ),
  home: Scaffold(body: page),
);

void wide(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(960, 675);
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets(
    'contact rail keeps return above bottom actions and short labels',
    (tester) async {
      wide(tester);
      var calls = 0;
      await tester.pumpWidget(
        app(
          NativePageBackground(
            child: ContactDetailPage(
              state: const ContactsState(
                selected: ContactRecord(
                  name: '合成联系人',
                  phone: '12345',
                  systemDialPhone: '12345',
                ),
              ),
              onBack: () {},
              onEdit: () {},
              onRetry: () {},
              onTask: () {},
              onCall: () => calls++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('拨号'), findsOneWidget);
      expect(find.text('新任务'), findsOneWidget);
      expect(tester.getCenter(find.text('拨号')).dy, greaterThan(400));
      expect(tester.getTopLeft(find.text('合成联系人')).dy, greaterThan(100));
      await tester.tap(find.text('拨号'));
      expect(calls, 1);
    },
  );

  testWidgets('dial and delete belong to the side rail in wide mode', (
    tester,
  ) async {
    wide(tester);
    await tester.pumpWidget(
      app(
        DialerPage(
          state: const DialerState(),
          onCountry: () {},
          onDigit: (_) {},
          onDelete: () {},
          onClear: () {},
          onDial: () {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.byKey(const Key('dial-call'))).dx,
      greaterThan(888),
    );
    expect(
      tester.getCenter(find.byKey(const Key('dial-delete'))).dx,
      greaterThan(888),
    );
    final first = tester.getRect(find.byKey(const Key('dial-key-1')));
    expect(first.height, lessThan(64));
    expect(first.height, greaterThanOrEqualTo(48));
  });

  testWidgets('memory more remains visible after scrolling content', (
    tester,
  ) async {
    wide(tester);
    await tester.pumpWidget(
      app(
        MemoryFrame(
          title: '记忆内容',
          busy: false,
          action: IconButton(
            key: const Key('memory-more-check'),
            onPressed: () {},
            icon: const Icon(Icons.more_horiz),
          ),
          body: ListView(
            children: List.generate(
              40,
              (i) => SizedBox(height: 60, child: Text('内容$i')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const Key('memory-more-check'))).top,
      greaterThanOrEqualTo(0),
    );
    expect(
      find.byKey(const Key('memory-more-check')).hitTestable(),
      findsOneWidget,
    );
  });

  for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
    testWidgets('side voice hint aligns with the microphone on $edge', (
      tester,
    ) async {
      wide(tester);
      await tester.pumpWidget(
        app(
          const Center(
            child: NativeVoicePressFeedback(
              active: false,
              cancel: false,
              cancelEpoch: 0,
              guideHint: '按住说话',
              hintToLeading: true,
              child: SizedBox(key: Key('voice-target'), width: 56, height: 56),
            ),
          ),
          edge: edge,
        ),
      );
      await tester.pumpAndSettle();
      final direction = edge == DouBarEdge.leading ? 'left' : 'right';
      final bubble = find.byKey(ValueKey('voice-guide-$direction-arrow'));
      expect(
        tester.getCenter(bubble).dy,
        tester.getCenter(find.byKey(const Key('voice-target'))).dy,
      );
      expect(
        find.byKey(const ValueKey('voice-guide-down-arrow')),
        findsNothing,
      );
    });
  }
}
