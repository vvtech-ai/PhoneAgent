import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/conversation/presentation/controller/voice_input_state.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/voice_composer_binding.dart';

const _viewports = [
  Size(430, 626),
  Size(430, 650),
  Size(960, 675),
  Size(720, 960),
  Size(680, 430),
];

Widget _app({
  bool dou = true,
  DouBarEdge edge = DouBarEdge.unspecified,
  double scale = 1,
  TargetPlatform platform = TargetPlatform.iOS,
  required Widget child,
}) => MaterialApp(
  theme: ThemeData(platform: platform),
  builder: (context, child) => TooltipVisibility(
    visible: false,
    child: MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: DouLayoutScope(
        data: DouLayoutData(enabled: dou, barEdge: edge),
        child: child!,
      ),
    ),
  ),
  home: Scaffold(body: child),
);

Widget _page({
  bool voiceMode = true,
  VoidCallback? onToggle,
  VoidCallback? onModels,
  VoiceComposerBinding? voice,
  VoidCallback? onStop,
  bool stopping = false,
}) => ConversationPage(
  state: ConversationState(
    entry: const ConversationEntry(sessionId: 'voice-rail-regression'),
    voiceMode: voiceMode,
  ),
  modelName: '原任务模型',
  onClose: () {},
  onToggle: onToggle ?? () {},
  onSend: (_) => false,
  onChoose: (_, _) => false,
  onRetry: () {},
  onNotice: (_) {},
  onModels: onModels ?? () {},
  onAttachments: () {},
  voice: voice,
  onStop: onStop,
  stopping: stopping,
);

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
}

void main() {
  for (final size in _viewports) {
    testWidgets('voice control belongs to the correct region at $size', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      _size(tester, size);
      await tester.pumpWidget(_app(child: _page()));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('conversation-voice-button'));
      expect(button, findsOneWidget);
      final rect = tester.getRect(button);
      final side = size.width < 600 || size.width > size.height;
      if (side) {
        expect(rect.center.dx, greaterThan(size.width - 90));
        expect(find.bySemanticsLabel('添加图片'), findsNothing);
        final mode = tester.getRect(find.byKey(const ValueKey('toggle-text')));
        expect(mode.bottom, lessThanOrEqualTo(rect.top));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      } else {
        expect(rect.center.dx, closeTo(size.width / 2, 1));
        expect(find.bySemanticsLabel('添加图片'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ordinary iPhone retains the bottom voice row and image action', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _size(tester, _viewports.first);
    await tester.pumpWidget(_app(dou: false, child: _page()));
    await tester.pumpAndSettle();
    final rect = tester.getRect(
      find.byKey(const ValueKey('conversation-voice-button')),
    );
    expect(rect.center.dx, closeTo(215, 1));
    expect(find.bySemanticsLabel('添加图片'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'right rail modes preserve draft and expose attachments in text',
    (tester) async {
      addTearDown(tester.view.reset);
      _size(tester, _viewports[2]);
      var voice = false;
      var modelOpens = 0;
      await tester.pumpWidget(
        _app(
          child: StatefulBuilder(
            builder: (_, update) => _page(
              voiceMode: voice,
              onModels: () => modelOpens++,
              onToggle: () => update(() => voice = !voice),
            ),
          ),
        ),
      );
      final input = find.byKey(const ValueKey('conversation-input'));
      final model = find.byKey(const ValueKey('conversation-model'));
      expect(find.text('原任务模型'), findsNothing);
      expect(find.bySemanticsLabel('通话模型：原任务模型'), findsOneWidget);
      await tester.tap(model);
      expect(modelOpens, 1);
      await tester.enterText(input, '保留原草稿');
      await tester.tap(find.byKey(const ValueKey('toggle-voice')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('添加图片'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('toggle-text')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, '保留原草稿');
      expect(find.bySemanticsLabel('添加图片'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'held voice gesture survives rail to bottom and back exactly once',
    (tester) async {
      addTearDown(tester.view.reset);
      _size(tester, _viewports[2]);
      var presses = 0, releases = 0, cancels = 0, toggles = 0;
      var phase = VoiceInputPhase.idle;
      await tester.pumpWidget(
        _app(
          child: StatefulBuilder(
            builder: (_, update) => _page(
              onToggle: () => toggles++,
              voice: VoiceComposerBinding(
                state: VoiceInputState(phase: phase),
                onPress: () {
                  presses++;
                  update(() => phase = VoiceInputPhase.recording);
                },
                onRelease: () => releases++,
                onCancel: () => cancels++,
              ),
            ),
          ),
        ),
      );
      final button = find.byKey(const ValueKey('conversation-voice-button'));
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('toggle-text')));
      expect(toggles, 0);
      _size(tester, _viewports[3]);
      await tester.pump();
      _size(tester, _viewports.first);
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(presses, 1);
      expect(releases, 1);
      expect(cancels, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'speech interruption and idle microphone share the rail capsule',
    (tester) async {
      addTearDown(tester.view.reset);
      _size(tester, _viewports[2]);
      for (final speaking in [true, false]) {
        await tester.pumpWidget(
          _app(
            child: _page(
              onStop: speaking ? () {} : null,
              voice: VoiceComposerBinding(
                state: const VoiceInputState(),
                canInterruptReply: speaking,
                onStopSpeech: () {},
                onPress: () {},
                onRelease: () {},
                onCancel: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        final button = find.byKey(
          ValueKey(
            speaking ? 'stop-current-processing' : 'conversation-voice-button',
          ),
        );
        final capsule = tester.getRect(
          find.byKey(const ValueKey('conversation-input-capsule')),
        );
        final control = tester.getRect(button);
        expect(capsule.top, lessThanOrEqualTo(control.top));
        expect(capsule.bottom, greaterThanOrEqualTo(control.bottom));
      }
    },
  );

  testWidgets('rail stop stays reachable and disabled while stopping', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _size(tester, _viewports.last);
    var stops = 0;
    await tester.pumpWidget(
      _app(child: _page(onStop: () => stops++, stopping: true)),
    );
    await tester.pump();
    final stop = find.byKey(const ValueKey('stop-current-processing'));
    expect(stop, findsOneWidget);
    expect(tester.getCenter(stop).dx, greaterThan(590));
    await tester.tap(stop);
    expect(stops, 0);
    expect(tester.widget<IconButton>(stop).onPressed, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('recording hint clears model and upward drag cancels once', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _size(tester, _viewports.first);
    var phase = VoiceInputPhase.idle;
    var cancels = 0, releases = 0;
    await tester.pumpWidget(
      _app(
        child: StatefulBuilder(
          builder: (_, update) => _page(
            voice: VoiceComposerBinding(
              state: VoiceInputState(phase: phase),
              onPress: () => update(() => phase = VoiceInputPhase.recording),
              onRelease: () => releases++,
              onCancel: () {
                cancels++;
                update(() => phase = VoiceInputPhase.idle);
              },
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('conversation-voice-button'))),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final hint = tester.getRect(find.text('松开发送 · 上滑取消'));
    final model = tester.getRect(
      find.byKey(const ValueKey('conversation-model')),
    );
    expect(model.overlaps(hint), isFalse, reason: 'model=$model hint=$hint');
    expect(hint.right, lessThan(_viewports.first.width - 60));
    await gesture.moveBy(const Offset(0, -80));
    await gesture.up();
    await tester.pump();
    expect(cancels, 1);
    expect(releases, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
    testWidgets(
      'model stays above capsule and hints follow the microphone on $edge',
      (tester) async {
        addTearDown(tester.view.reset);
        _size(tester, _viewports[2]);
        final boundary = GlobalKey();
        var hint = '';
        var phase = VoiceInputPhase.idle;
        late StateSetter update;
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: _app(
              edge: edge,
              child: StatefulBuilder(
                builder: (_, setState) {
                  update = setState;
                  return _page(
                    voice: VoiceComposerBinding(
                      guideHint: hint,
                      state: VoiceInputState(phase: phase),
                      onPress: () => update(() {
                        hint = '';
                        phase = VoiceInputPhase.connecting;
                      }),
                      onRelease: () =>
                          update(() => phase = VoiceInputPhase.idle),
                      onCancel: () =>
                          update(() => phase = VoiceInputPhase.idle),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final model = find.byKey(const ValueKey('conversation-model'));
        final mic = find.byKey(const ValueKey('conversation-voice-button'));
        final center = tester.getCenter(mic);
        final sample =
            center + Offset(edge == DouBarEdge.leading ? 52 : -52, 18);
        final capsule = tester.getRect(
          find.byKey(const ValueKey('conversation-input-capsule')),
        );
        expect(capsule.contains(sample), isFalse);
        // Sample the rendered frame outside the capsule, not just painter bounds.
        Future<int> greenMinusRed() async {
          final result = await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            try {
              final bytes = (await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              final at =
                  4 * (sample.dy.floor() * image.width + sample.dx.floor());
              return bytes.getUint8(at + 1) - bytes.getUint8(at);
            } finally {
              image.dispose();
            }
          });
          return result!;
        }

        final rest = tester.getRect(model);
        expect(rest.size, const Size.square(48));
        expect(rest.center.dx, closeTo(capsule.center.dx, .1));
        expect(capsule.top - rest.bottom, closeTo(8, .1));
        void expectMicHint(String text) {
          final bubble = tester.getRect(find.text(text));
          expect(bubble.center.dy, closeTo(center.dy, 1));
          if (edge == DouBarEdge.leading) {
            expect(bubble.left, greaterThan(tester.getRect(mic).right));
          } else {
            expect(bubble.right, lessThan(tester.getRect(mic).left));
          }
        }

        final idleColor = await greenMinusRed();
        for (final withGuide in [false, true]) {
          if (withGuide) {
            update(() => hint = '按住说话');
            await tester.pumpAndSettle();
            expect(tester.getRect(model), rest);
            expectMicHint('按住说话');
          }
          final before = tester.getRect(model);
          final gesture = await tester.startGesture(center);
          await tester.pump();
          expect(tester.getRect(model), before);
          update(() => phase = VoiceInputPhase.recording);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.getRect(model), before);
          expect(
            tester.getRect(find.text('松开发送 · 上滑取消')).overlaps(before),
            isFalse,
          );
          expectMicHint('松开发送 · 上滑取消');
          expect(tester.widget<IconButton>(model).onPressed, isNull);
          expect(await greenMinusRed(), greaterThan(idleColor + 4));
          await gesture.moveBy(const Offset(0, -80));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.getRect(model), before);
          expectMicHint('松手取消');
          expect(await greenMinusRed(), lessThan(idleColor - 4));
          await gesture.up();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1300));
          await tester.pumpAndSettle();
          expect(tester.getRect(model), rest);
        }
      },
    );
  }

  testWidgets('short large-text keyboard layout keeps stop scrollable', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _size(tester, const Size(680, 430));
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpWidget(_app(scale: 2.4, child: _page(onStop: () {})));
    await tester.pumpAndSettle();
    final stop = find.byKey(const ValueKey('stop-current-processing'));
    await tester.ensureVisible(stop);
    await tester.pumpAndSettle();
    final rect = tester.getRect(stop);
    expect(rect.bottom, lessThanOrEqualTo(190));
    expect(rect.width, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('finalizing rail voice cannot start a second capture', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _size(tester, _viewports.first);
    var presses = 0;
    await tester.pumpWidget(
      _app(
        child: _page(
          voice: VoiceComposerBinding(
            state: const VoiceInputState(phase: VoiceInputPhase.finalizing),
            onPress: () => presses++,
            onRelease: () {},
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('conversation-voice-button')));
    expect(presses, 0);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('toggle-text')))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Android retains original voice and attachment row', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _size(tester, _viewports.first);
    await tester.pumpWidget(
      _app(dou: false, platform: TargetPlatform.android, child: _page()),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .getCenter(find.byKey(const ValueKey('conversation-voice-button')))
          .dx,
      closeTo(215, 1),
    );
    expect(find.bySemanticsLabel('添加图片'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
