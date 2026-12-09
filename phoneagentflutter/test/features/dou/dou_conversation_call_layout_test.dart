import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dou_resize_cycle.dart';

import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/conversation_composer.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/conversation/presentation/controller/voice_input_state.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/voice_composer_binding.dart';
import 'package:phone_agent/features/dialer/presentation/controller/dialer_controller.dart';
import 'package:phone_agent/features/dialer/presentation/pages/dialer_page.dart';
import 'package:phone_agent/features/calls/domain/call_session.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_presentation.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_session_state.dart';
import 'package:phone_agent/features/calls/presentation/pages/call_session_page.dart';
import 'package:phone_agent/features/translation/domain/translation_call_view.dart';
import 'package:phone_agent/features/translation/presentation/pages/translation_call_page.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_call_controls.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_transcript_thread.dart';

const _sizes = [
  Size(430, 626),
  Size(430, 650),
  Size(960, 675),
  Size(720, 960),
  Size(680, 430),
];

Widget _app(
  Widget child, {
  double scale = 1,
  bool enabled = true,
  DouLayoutData? data,
}) => MaterialApp(
  theme: ThemeData(platform: TargetPlatform.iOS),
  builder: (context, child) => TooltipVisibility(
    visible: false,
    child: MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: DouLayoutScope(
        data: data ?? DouLayoutData(enabled: enabled),
        child: child!,
      ),
    ),
  ),
  home: child,
);

void _view(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
}

void main() {
  for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
    testWidgets('wide translation content keeps a separate gutter on $edge', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      const size = Size(960, 675);
      _view(tester, size);
      const state = TranslationCallView(
        phase: TranslationPhase.ringing,
        transcripts: [
          TranslationTranscript(
            id: 'gutter',
            leg: 'merchant',
            source: 'Hello',
            translated: '您好',
          ),
        ],
      );
      final data = DouLayoutData(enabled: true, barEdge: edge);
      await tester.pumpWidget(
        _app(
          TranslationCallPage(
            state: state,
            target: '10086',
            controls: TranslationCallControls(
              state: state,
              onMute: () {},
              onSpeaker: () {},
              onPad: () {},
              onDigit: (_) {},
              onHangup: () {},
            ),
          ),
          data: data,
        ),
      );
      await tester.pumpAndSettle();
      final rail = DouLayoutMetrics.from(
        data,
        size,
      ).railWidth(TextScaler.noScaling);
      final transcript = tester.getRect(
        find.byType(TranslationTranscriptThread),
      );
      if (edge == DouBarEdge.trailing) {
        expect(size.width - rail - transcript.right, closeTo(18, .1));
      } else {
        final identity = find.text('10086');
        final identityCenter = tester.getCenter(identity).dx;
        // The left identity uses 38% of the inner, padded pane.
        expect(
          identityCenter,
          closeTo(rail + 18 + (size.width - rail - 36) * .38 / 2, 2),
        );
      }
      expect(find.bySemanticsLabel('挂断').hitTestable(), findsOneWidget);
    });
  }

  testWidgets(
    'long outer-screen history scrolls independently of the dial pad',
    (tester) async {
      addTearDown(tester.view.reset);
      _view(tester, const Size(466, 678));
      var digit = '';
      Widget page(int count) => _app(
        DialerPage(
          state: const DialerState(),
          translationHistory: true,
          onCountry: () {},
          onDigit: (value) => digit = value,
          onDelete: () {},
          onClear: () {},
          onDial: () {},
          onClose: () {},
          configuration: const Text('翻译语言'),
          suggestions: Column(
            children: [
              for (var i = 0; i < count; i++)
                SizedBox(height: 48, child: Text('通话记录 $i')),
            ],
          ),
        ),
      );
      await tester.pumpWidget(page(1));
      await tester.pumpAndSettle();
      final config = find.text('翻译语言');
      final lastKey = find.byKey(const Key('dial-key-#'));
      final configRect = tester.getRect(config);
      final keyRect = tester.getRect(lastKey);
      await tester.pumpWidget(page(60));
      await tester.pumpAndSettle();
      expect(tester.getRect(lastKey), keyRect);
      await tester.ensureVisible(find.text('通话记录 59'));
      await tester.pumpAndSettle();
      expect(find.text('通话记录 59').hitTestable(), findsOneWidget);
      expect(tester.getRect(config), configRect);
      expect(tester.getRect(lastKey), keyRect);
      await tester.tap(lastKey);
      expect(digit, '#');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'translation dial history starts below number and close survives call pop',
    (tester) async {
      addTearDown(tester.view.reset);
      _view(tester, const Size(466, 678));
      const first = Key('translation-history-first');
      const close = ValueKey('dou-dial-close');
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (dialContext) => DialerPage(
                      state: const DialerState(),
                      translationHistory: true,
                      suggestions: const SizedBox(key: first, height: 48),
                      onCountry: () {},
                      onDigit: (_) {},
                      onDelete: () {},
                      onClear: () {},
                      onClose: () => Navigator.of(dialContext).pop(),
                      onDial: () => Navigator.of(dialContext).push<void>(
                        MaterialPageRoute(
                          builder: (callContext) => Scaffold(
                            body: TextButton(
                              onPressed: () => Navigator.of(callContext).pop(),
                              child: const Text('结束模拟通话'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('打开翻译拨号'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开翻译拨号'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(first)).dy, lessThan(150));
      await tester.tap(find.byKey(const Key('dial-call')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('结束模拟通话'));
      await tester.pumpAndSettle();
      expect(find.byKey(close).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(close));
      await tester.pumpAndSettle();
      expect(find.text('打开翻译拨号'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('native outer inset is used once and actions clear the camera', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _view(tester, const Size(466, 678));
    tester.view.padding = const FakeViewPadding(right: 84, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(right: 84, bottom: 34);
    var closes = 0;
    await tester.pumpWidget(
      _app(
        DialerPage(
          state: const DialerState(),
          onCountry: () {},
          onDigit: (_) {},
          onDelete: () {},
          onClear: () {},
          onDial: () {},
          onClose: () => closes++,
        ),
        data: const DouLayoutData(
          enabled: true,
          barEdge: DouBarEdge.trailing,
          systemInsets: EdgeInsets.only(right: 84, bottom: 34),
          regions: [
            DouReservedRegion(
              id: 'camera',
              kind: DouRegionKind.occlusion,
              rect: Rect.fromLTWH(382, 0, 84, 140),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final close = find.byKey(const ValueKey('dou-dial-close'));
    final rect = tester.getRect(close);
    expect(rect.center.dx, greaterThanOrEqualTo(382));
    expect(rect.right, lessThanOrEqualTo(466));
    expect(rect.top, greaterThanOrEqualTo(140));
    expect(rect.bottom, lessThanOrEqualTo(644));
    await tester.tap(close);
    expect(closes, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('camera region activation keeps the mounted editor and draft', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    _view(tester, _sizes[2]);
    var regions = <DouReservedRegion>[];
    late StateSetter change;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, update) {
              change = update;
              return DouLayoutScope(
                data: DouLayoutData(enabled: true, regions: regions),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ConversationComposer(
                    voiceMode: false,
                    canSend: true,
                    modelName: '当前模型',
                    onToggle: () {},
                    onSend: (_) => false,
                    onNotice: (_) {},
                    onModels: () {},
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '保持当前输入身份');
    final editor = tester.state<EditableTextState>(find.byType(EditableText));
    for (final active in [true, false, true]) {
      change(
        () => regions = active
            ? [
                const DouReservedRegion(
                  id: 'camera',
                  kind: DouRegionKind.occlusion,
                  rect: Rect.fromLTWH(0, 0, 60, 60),
                ),
              ]
            : [],
      );
      await tester.pump();
      expect(
        tester.state<EditableTextState>(find.byType(EditableText)),
        same(editor),
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '保持当前输入身份',
      );
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets(
    'DOU rail switches mode once and keeps task draft with keyboard',
    (tester) async {
      addTearDown(tester.view.reset);
      _view(tester, _sizes[0]);
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      var voiceMode = false, toggles = 0, speechToggles = 0;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: StatefulBuilder(
              builder: (context, change) => ConversationPage(
                state: ConversationState(
                  entry: const ConversationEntry(sessionId: 'same-task'),
                  voiceMode: voiceMode,
                ),
                modelName: '原任务模型',
                onClose: () {},
                onToggle: () => change(() {
                  toggles++;
                  voiceMode = !voiceMode;
                }),
                onSend: (_) => false,
                onChoose: (_, _) => false,
                onRetry: () {},
                onNotice: (_) {},
                onModels: () {},
                voice: VoiceComposerBinding(
                  state: const VoiceInputState(),
                  onPress: () {},
                  onRelease: () {},
                  onCancel: () {},
                  onToggleSpeech: () => speechToggles++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('conversation-input')),
        '原任务未发送草稿',
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('conversation-speech-toggle')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('conversation-speech-toggle')),
      );
      expect(speechToggles, 1);
      await tester.tap(find.byKey(const ValueKey('toggle-voice')));
      await tester.pump();
      expect(toggles, 1);
      expect(find.byKey(const ValueKey('toggle-text')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('toggle-text')));
      await tester.pump();
      expect(toggles, 2);
      final input = tester.widget<TextField>(
        find.byKey(const ValueKey('conversation-input')),
      );
      expect(input.controller!.text, '原任务未发送草稿');
      expect(find.text('原任务模型'), findsNothing);
      expect(find.bySemanticsLabel('通话模型：原任务模型'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'composer keeps controller focus selection and composing on reflow',
    (tester) async {
      addTearDown(tester.view.reset);
      _view(tester, _sizes[2]);
      var sends = 0;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ConversationComposer(
                voiceMode: false,
                canSend: true,
                modelName: '当前任务模型',
                onToggle: () {},
                onSend: (_) {
                  sends++;
                  return true;
                },
                onNotice: (_) {},
                onModels: () {},
              ),
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('conversation-input'));
      await tester.tap(field);
      final original = tester.widget<TextField>(field);
      final value = TextEditingValue(
        text: '保留正在输入的草稿',
        selection: const TextSelection.collapsed(offset: 5),
        composing: const TextRange(start: 3, end: 5),
      );
      original.controller!.value = value;
      await tester.pump();
      final initialX = tester.getTopLeft(field).dx;
      await tester.tap(find.byKey(const ValueKey('dou-composer-dock')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getTopLeft(field).dx, lessThan(initialX));
      for (final size in _sizes) {
        _view(tester, size);
        tester.view.viewInsets = const FakeViewPadding(bottom: 180);
        await tester.pump();
        final current = tester.widget<TextField>(field);
        expect(current.controller, same(original.controller));
        expect(current.focusNode, same(original.focusNode));
        expect(current.focusNode!.hasFocus, isTrue);
        expect(current.controller!.value, value);
        expect(find.text('当前任务模型'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('send-text')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('send-text')));
      expect(sends, 1);
    },
  );

  testWidgets(
    'busy voice lease locks docking without cancelling during resize',
    (tester) async {
      addTearDown(tester.view.reset);
      _view(tester, _sizes[2]);
      var cancels = 0;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ConversationComposer(
                voiceMode: false,
                canSend: true,
                modelName: '任务模型',
                onToggle: () {},
                onSend: (_) => false,
                onNotice: (_) {},
                onModels: () {},
                voice: VoiceComposerBinding(
                  state: const VoiceInputState(
                    phase: VoiceInputPhase.finalizing,
                  ),
                  onPress: () {},
                  onRelease: () {},
                  onCancel: () => cancels++,
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('dou-composer-dock')))
            .onPressed,
        isNull,
      );
      for (final size in _sizes) {
        _view(tester, size);
        await tester.pump();
        expect(cancels, 0);
        expect(tester.takeException(), isNull);
      }
    },
  );

  for (final size in _sizes) {
    testWidgets(
      'DOU dialer $size large text retains records rates and callbacks',
      (tester) async {
        addTearDown(tester.view.reset);
        _view(tester, size);
        var digits = '', calls = 0, closes = 0;
        await tester.pumpWidget(
          _app(
            DialerPage(
              state: const DialerState(),
              translationHistory: true,
              onCountry: () {},
              onDigit: (value) => digits += value,
              onDelete: () {},
              onClear: () {},
              onDial: () => calls++,
              onClose: () => closes++,
              suggestions: const Text('原通话记录'),
              configuration: const Text('原翻译配置'),
              bottomNote: const Text('来自当前模型的实际报价'),
            ),
            scale: 2,
            data: size == const Size(960, 675)
                ? const DouLayoutData(
                    enabled: true,
                    barEdge: DouBarEdge.trailing,
                    systemInsets: EdgeInsets.only(right: 84),
                  )
                : null,
          ),
        );
        expect(find.text('原通话记录'), findsOneWidget);
        expect(find.text('来自当前模型的实际报价'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('dial-key-9')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dial-key-9')));
        expect(digits, '9');
        final note = find.text('来自当前模型的实际报价');
        await tester.ensureVisible(note);
        await tester.pumpAndSettle();
        final pricing = tester.getRect(note);
        final lastKey = tester.getRect(find.byKey(const Key('dial-key-0')));
        expect(pricing.top, greaterThanOrEqualTo(lastKey.bottom));
        expect(pricing.center.dx, closeTo(lastKey.center.dx, 1));
        expect(pricing.bottom, lessThanOrEqualTo(size.height));
        if (size == _sizes[3]) {
          final dial = tester.getRect(find.byKey(const Key('dial-call')));
          expect(pricing.top, greaterThanOrEqualTo(dial.bottom));
        }
        await tester.ensureVisible(find.byKey(const Key('dial-call')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dial-call')));
        expect(calls, 1);
        final close = find.byKey(
          size == _sizes[3]
              ? const Key('dial-close')
              : const ValueKey('dou-dial-close'),
        );
        await tester.ensureVisible(close);
        await tester.pumpAndSettle();
        if (size == const Size(960, 675)) {
          expect(tester.getRect(close).center.dx, 902);
        }
        await tester.tap(close);
        expect(closes, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DOU call $size large text preserves real connecting and hangup',
      (tester) async {
        addTearDown(tester.view.reset);
        _view(tester, size);
        var hangups = 0;
        final state = CallSessionState(
          target: CallSessionTarget(taskId: 'task'),
          phase: CallSessionPhase.observing,
        );
        await tester.pumpWidget(
          _app(
            CallSessionPage(
              state: state,
              monitor: const CallMonitorView(),
              modelName: '当前通话模型',
              targetName: '当前真实目标',
              phoneNumber: '10086',
              seconds: 18,
              onMonitor: () {},
              onHangup: () => hangups++,
              onSource: () {},
            ),
            scale: 2,
          ),
        );
        expect(find.text('接通中'), findsOneWidget);
        await douResizeCycle(
          tester,
          target: find.byKey(const ValueKey('call-挂断')),
          label: 'single-call',
        );
        expect(find.textContaining('已接通'), findsNothing);
        await tester.ensureVisible(find.byKey(const ValueKey('call-挂断')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('call-挂断')));
        expect(hangups, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DOU translation $size large text retains transcript and controls',
      (tester) async {
        addTearDown(tester.view.reset);
        _view(tester, size);
        const state = TranslationCallView(
          phase: TranslationPhase.ringing,
          transcripts: [
            TranslationTranscript(
              id: 'line',
              leg: 'merchant',
              source: 'Hello',
              translated: '您好',
            ),
          ],
        );
        var mutes = 0, hangups = 0;
        await tester.pumpWidget(
          _app(
            TranslationCallPage(
              state: state,
              target: '10086',
              controls: TranslationCallControls(
                state: state,
                onMute: () => mutes++,
                onSpeaker: () {},
                onPad: () {},
                onDigit: (_) {},
                onHangup: () => hangups++,
              ),
            ),
            scale: 2,
          ),
        );
        expect(find.text('正在振铃'), findsOneWidget);
        expect(find.text('您好'), findsOneWidget);
        final hangup = find.bySemanticsLabel('挂断');
        await douResizeCycle(tester, target: hangup, label: 'translation-call');
        if (size != _sizes[3]) {
          expect(hangup.hitTestable(), findsOneWidget);
          expect(tester.getCenter(hangup).dy, greaterThan(size.height * .65));
        }
        await tester.ensureVisible(find.bySemanticsLabel('静音'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('静音'));
        expect(mutes, 1);
        await tester.ensureVisible(find.bySemanticsLabel('挂断'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('挂断'));
        expect(hangups, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
