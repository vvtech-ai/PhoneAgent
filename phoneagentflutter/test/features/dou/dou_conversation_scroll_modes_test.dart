import 'package:phone_agent/core/design/keyboard_dismiss_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/frosted_scroll_frame.dart';
import 'package:phone_agent/features/conversation/domain/conversation_messages.dart';
import 'package:phone_agent/features/conversation/domain/receipts/call_receipt.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/conversation/presentation/controller/voice_input_state.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_route.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_conversation_background.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/voice_composer_binding.dart';

import '../../support/apology_provider_fixture.dart';
import '../../support/pump_ui_transitions.dart';

const _sizes = [
  Size(430, 626),
  Size(430, 650),
  Size(960, 675),
  Size(720, 960),
  Size(680, 430),
];
final _messages = List.generate(
  30,
  (i) => ConversationMessage(
    id: 'scroll-$i',
    role: i.isEven ? MessageRole.assistant : MessageRole.user,
    text: '合成消息 $i',
  ),
);

Widget _app({
  required bool dou,
  double scale = 1,
  List<ConversationMessage>? messages,
  String hint = '',
  DouLayoutData? layout,
}) => MaterialApp(
  theme: ThemeData(platform: TargetPlatform.iOS),
  builder: (context, child) => DouLayoutScope(
    data: layout ?? DouLayoutData(enabled: dou),
    child: MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: KeyboardDismissSurface(
        child: TooltipVisibility(visible: false, child: child!),
      ),
    ),
  ),
  home: Scaffold(
    body: NativeConversationBackground(
      child: _ModePage(messages: messages ?? _messages, hint: hint),
    ),
  ),
);

class _ModePage extends StatefulWidget {
  const _ModePage({required this.messages, this.hint = ''});
  final List<ConversationMessage> messages;
  final String hint;
  @override
  State<_ModePage> createState() => _ModePageState();
}

class _ModePageState extends State<_ModePage> {
  bool voice = false;
  @override
  Widget build(BuildContext context) => ConversationPage(
    state: ConversationState(
      entry: const ConversationEntry(sessionId: 'scroll-modes'),
      voiceMode: voice,
      messages: widget.messages,
    ),
    modelName: '合成模型',
    onClose: () {},
    onToggle: () => setState(() => voice = !voice),
    onSend: (_) => false,
    onChoose: (_, _) => false,
    onRetry: () {},
    onNotice: (_) {},
    onModels: () {},
    voice: VoiceComposerBinding(
      state: const VoiceInputState(),
      guideHint: widget.hint,
      onPress: () {},
      onRelease: () {},
      onCancel: () {},
    ),
  );
}

final _list = find.byKey(const ValueKey('conversation-timeline'));

Future<void> _toggle(WidgetTester tester, bool toVoice) async {
  await tester.tap(
    find.byKey(ValueKey(toVoice ? 'toggle-voice' : 'toggle-text')),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('only the Duo inner portrait composer uses the bottom mask', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final mask = find.byType(FrostedScrollSurface);
    const inner = DouLayoutData(enabled: true, innerDisplay: true);
    tester.view.physicalSize = const Size(669, 951);
    await tester.pumpWidget(_app(dou: true, layout: inner, hint: '按住说话'));
    await tester.pumpAndSettle();
    final scroll = tester.widget<ListView>(_list).controller!;
    for (final voice in [false, true]) {
      if (voice) await _toggle(tester, true);
      expect(mask, findsOneWidget);
      expect(
        find.descendant(of: mask, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('合成消息 29')).dy,
        lessThanOrEqualTo(tester.getTopLeft(mask).dy),
      );
    }
    await _toggle(tester, false);
    tester.view.physicalSize = const Size(951, 669);
    await tester.pumpAndSettle();
    expect(mask, findsNothing);

    tester.view.physicalSize = const Size(466, 678);
    await tester.pumpWidget(
      _app(
        dou: true,
        layout: const DouLayoutData(enabled: true, outerDisplay: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(mask, findsNothing);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(_app(dou: false));
    await tester.pumpAndSettle();
    expect(mask, findsNothing);
    expect(tester.takeException(), isNull);
  });

  const outer = DouLayoutData(
    enabled: true,
    outerDisplay: true,
    barEdge: DouBarEdge.trailing,
  );
  const inner = DouLayoutData(enabled: true, innerDisplay: true);
  for (final (name, size, platform, layout) in [
    ('iPhone', const Size(390, 844), TargetPlatform.iOS, const DouLayoutData()),
    (
      'Android',
      const Size(390, 844),
      TargetPlatform.android,
      const DouLayoutData(),
    ),
    ('Duo outer', const Size(466, 678), TargetPlatform.iOS, outer),
    ('Duo inner landscape', const Size(951, 669), TargetPlatform.iOS, inner),
    ('Duo inner portrait', const Size(669, 951), TargetPlatform.iOS, inner),
  ]) {
    testWidgets('$name conversation keeps its original input geometry', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      final ios = platform == TargetPlatform.iOS;
      final inset = ios ? 34.0 : 48.0;
      tester.view.viewPadding = FakeViewPadding(bottom: inset);
      tester.view.padding = FakeViewPadding(bottom: inset);
      addTearDown(tester.view.reset);
      const entry = ConversationEntry(sessionId: 'ordinary-composer');
      final fixture = ApologyProviderFixture(entry);
      addTearDown(fixture.dispose);
      await fixture.open(tester);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: fixture.container,
          child: MaterialApp(
            theme: ThemeData(platform: platform),
            home: DouLayoutScope(
              data: layout,
              child: const ConversationRoute(entry: entry),
            ),
          ),
        ),
      );
      await fixture.complete(tester);
      await tester.pumpUntilUiSettled();
      final input = find.byKey(const ValueKey('conversation-text-capsule'));
      final notice = find.text('内容由AI生成');
      final noticeBottom = size.height - inset - (ios ? 10 : 20);
      expect(tester.getRect(notice).bottom, noticeBottom);
      await _toggle(tester, false);
      expect(tester.getRect(notice).bottom, noticeBottom);
      expect(
        tester.getRect(notice).top - tester.getRect(input).bottom,
        ios ? 18 : 8,
      );
      final model = find.byKey(const ValueKey('conversation-model'));
      if (layout.outerDisplay ||
          layout.innerDisplay && size.width > size.height) {
        final capsule = find.byKey(
          const ValueKey('conversation-input-capsule'),
        );
        expect(tester.getRect(capsule).top - tester.getRect(model).bottom, 8);
      } else {
        expect(tester.getRect(input).top - tester.getRect(model).bottom, 8);
      }
      if (layout.innerDisplay && size.height > size.width) {
        expect(
          tester.getTopLeft(find.byType(FrostedScrollSurface)).dy,
          tester.getTopLeft(model).dy,
        );
      }
      final inputBeforeKeyboard = tester.getRect(input);
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      await tester.pumpAndSettle();
      expect(tester.getRect(notice).bottom, size.height - 250 - 8);
      expect(tester.getSize(input), inputBeforeKeyboard.size);
      expect(input.hitTestable(), findsOneWidget);

      tester.view.viewInsets = FakeViewPadding.zero;
      tester.view.padding = FakeViewPadding(bottom: inset);
      await tester.pumpAndSettle();
      await _toggle(tester, true);
      await _toggle(tester, false);
      expect(tester.getRect(input), inputBeforeKeyboard);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  testWidgets('DOU preserves completed system scrolls without drag details', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(dou: true));
    await tester.pumpAndSettle();
    await _toggle(tester, true);
    await _toggle(tester, false);
    final controller = tester.widget<ListView>(_list).controller!;
    final movement = controller.animateTo(
      200,
      duration: const Duration(milliseconds: 100),
      curve: Curves.linear,
    );
    await tester.pumpAndSettle();
    await movement;
    final offset = controller.offset;
    expect(controller.position.extentAfter, greaterThan(100));
    await _toggle(tester, true);
    expect(controller.offset, closeTo(offset, .01));
  });

  testWidgets('DOU wheel history scroll is not overridden by a mode switch', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(dou: true));
    await tester.pumpAndSettle();
    await _toggle(tester, true);
    await _toggle(tester, false);
    final controller = tester.widget<ListView>(_list).controller!;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getTopLeft(_list) + const Offset(60, 80),
        scrollDelta: const Offset(0, -220),
      ),
    );
    await tester.pumpAndSettle();
    final offset = controller.offset;
    expect(controller.position.extentAfter, greaterThan(100));
    await _toggle(tester, true);
    expect(controller.offset, closeTo(offset, .01));
    expect(tester.takeException(), isNull);
  });

  for (final entry in {
    'leading': const DouLayoutData(enabled: true, barEdge: DouBarEdge.leading),
    'trailing': const DouLayoutData(
      enabled: true,
      barEdge: DouBarEdge.trailing,
    ),
    'partial': const DouLayoutData(
      enabled: true,
      barEdge: DouBarEdge.trailing,
      regions: [
        DouReservedRegion(
          id: 'fold',
          kind: DouRegionKind.division,
          rect: Rect.fromLTWH(470, 0, 20, 675),
        ),
      ],
    ),
  }.entries) {
    testWidgets(
      'DOU ${entry.key} keeps mode viewport inside keyboard and fold bounds',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(960, 675);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(dou: true, layout: entry.value, scale: 2));
        await tester.pumpAndSettle();
        final original = tester.getRect(_list);
        if (entry.key == 'partial') {
          expect(original.right, lessThanOrEqualTo(470));
        }
        await _toggle(tester, true);
        expect(tester.getRect(_list), original);
        tester.view.viewInsets = const FakeViewPadding(bottom: 160);
        await tester.pumpAndSettle();
        final keyboard = tester.getRect(_list);
        expect(keyboard.bottom, lessThan(original.bottom));
        await _toggle(tester, false);
        expect(tester.getRect(_list), keyboard);
        tester.view.viewInsets = const FakeViewPadding();
        await tester.pumpAndSettle();
        expect(tester.getRect(_list), original);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'DOU multiline draft changes tail clearance without shrinking viewport',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 675);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(dou: true));
      await tester.pumpAndSettle();
      final bounds = tester.getRect(_list);
      final controller = tester.widget<ListView>(_list).controller!;
      await _toggle(tester, true);
      await _toggle(tester, false);
      final input = find.byKey(const ValueKey('conversation-input'));
      const draft = '第一行\n第二行\n第三行\n第四行\n第五行';
      await tester.enterText(input, draft);
      await tester.pumpAndSettle();
      expect(tester.getRect(_list), bounds);
      expect(controller.position.extentAfter, lessThanOrEqualTo(.5));
      expect(
        tester.getBottomLeft(find.text('合成消息 29')).dy,
        lessThanOrEqualTo(tester.getTopLeft(input).dy),
      );
      await _toggle(tester, true);
      await _toggle(tester, false);
      expect(tester.widget<TextField>(input).controller!.text, draft);
      expect(controller.position.extentAfter, lessThanOrEqualTo(.5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('DOU reaches the real tail after mixed cards finish layout', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    final messages = [
      ..._messages.take(12),
      const ConversationMessage(
        id: 'local:apology:scroll',
        role: MessageRole.assistant,
        text: '独立提示',
        options: [ConversationOption('选项甲', ''), ConversationOption('选项乙', '')],
      ),
      ConversationMessage(
        id: 'receipt',
        role: MessageRole.assistant,
        text: '',
        receipt: CallReceipt(
          attemptId: 'synthetic',
          status: 'COMPLETED',
          metadata: const {'agentOutcome': 'SUCCESS'},
          targetName: '合成联系人',
          headline: '合成末条结果',
          transcript: 'AI：合成转写。\n对方：合成回复。',
        ),
      ),
    ];
    await tester.pumpWidget(_app(dou: true, messages: messages, hint: '按住说话'));
    await tester.pumpAndSettle();
    final controller = tester.widget<ListView>(_list).controller!;
    await _toggle(tester, true);
    expect(controller.position.extentAfter, lessThanOrEqualTo(.5));
    await _toggle(tester, false);
    expect(controller.position.extentAfter, lessThanOrEqualTo(.5));
    expect(
      tester.getBottomLeft(find.text('合成联系人')).dy,
      lessThanOrEqualTo(
        tester
            .getTopLeft(find.byKey(const ValueKey('dou-composer-backdrop')))
            .dy,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in _sizes) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('DOU keeps viewport across input modes $size / $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(dou: true, scale: scale, hint: '按住说话'));
        await tester.pumpAndSettle();
        final bounds = tester.getRect(_list);
        final backdrop = find.byKey(const ValueKey('dou-composer-backdrop'));
        expect(
          (tester.widget<DecoratedBox>(backdrop).decoration as BoxDecoration)
              .gradient,
          isNotNull,
        );
        final controller = tester.widget<ListView>(_list).controller!;
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        await _toggle(tester, true);
        expect(tester.getRect(_list), bounds, reason: '模式切换不能改变正文滚动视口');
        expect(
          (tester.widget<DecoratedBox>(backdrop).decoration as BoxDecoration)
              .gradient,
          isNull,
        );
        expect(
          find
              .ancestor(
                of: find.text('合成消息 29'),
                matching: find.byType(DecoratedBox),
              )
              .first
              .hitTestable(),
          findsOneWidget,
        );
        expect(
          tester.getBottomLeft(find.text('合成消息 29')).dy,
          lessThanOrEqualTo(tester.getTopLeft(backdrop).dy),
        );
        await _toggle(tester, false);
        expect(tester.getRect(_list), bounds);
        expect(tester.widget<ListView>(_list).controller, same(controller));
        final composerTop = tester
            .getTopLeft(find.byKey(const ValueKey('conversation-text-capsule')))
            .dy;
        expect(
          tester.getBottomLeft(find.text('合成消息 29')).dy,
          lessThanOrEqualTo(composerTop),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'DOU reading position and draft survive mode and keyboard changes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 675);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(dou: true));
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('conversation-input'));
      await tester.enterText(input, '未发送的草稿');
      final controller = tester.widget<ListView>(_list).controller!;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.dragFrom(
        tester.getTopLeft(_list) + const Offset(50, 80),
        const Offset(0, 200),
      );
      await tester.pumpAndSettle();
      final offset = controller.offset;
      final bounds = tester.getRect(_list);
      await _toggle(tester, true);
      expect(tester.getRect(_list), bounds);
      expect(controller.offset, closeTo(offset, .01));
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      await tester.pumpAndSettle();
      final keyboardBounds = tester.getRect(_list);
      await _toggle(tester, false);
      expect(tester.getRect(_list), keyboardBounds);
      expect(controller.offset, closeTo(offset, .01));
      expect(tester.widget<TextField>(input).controller!.text, '未发送的草稿');
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [const Size(466, 678), const Size(951, 669)]) {
    testWidgets('DOU pulls the keyboard down in a short dialogue $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = size * 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(dou: true, messages: [_messages.first]));
      final close = find.byKey(const ValueKey('close-conversation'));
      expect(tester.getTopLeft(close).dy, lessThan(100));
      expect(close.hitTestable(), findsOneWidget);
      final input = find.byKey(const ValueKey('conversation-input'));
      await tester.enterText(input, '保留这段草稿');
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      final focus = tester.widget<TextField>(input).focusNode!;
      final start = tester.getTopLeft(_list) + const Offset(5, 30);
      expect(focus.hasFocus, isTrue);
      await tester.timedDragFrom(
        start,
        const Offset(0, -42),
        const Duration(milliseconds: 240),
      );
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      await tester.tap(input);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      await tester.timedDragFrom(
        start,
        const Offset(0, 100),
        const Duration(milliseconds: 240),
      );
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      expect(tester.widget<TextField>(input).controller!.text, '保留这段草稿');
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      await tester.tap(input);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('DOU empty dialogue keeps the same viewport across input modes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 626);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(dou: true, messages: const []));
    await tester.pumpAndSettle();
    final bounds = tester.getRect(_list);
    await _toggle(tester, true);
    expect(tester.getRect(_list), bounds);
    await _toggle(tester, false);
    expect(tester.getRect(_list), bounds);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ordinary iPhone retains its original below-list composer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 626);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(dou: false));
    await tester.pumpAndSettle();
    final text = tester.getRect(_list);
    await _toggle(tester, true);
    expect(tester.getRect(_list).height, isNot(text.height));
    expect(
      tester.getRect(_list).bottom,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('conversation-voice-button')))
            .dy,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
