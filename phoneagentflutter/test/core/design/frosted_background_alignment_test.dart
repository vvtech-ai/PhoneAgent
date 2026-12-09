import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/frosted_scroll_frame.dart';
import 'package:phone_agent/core/design/frosted_page_background.dart';
import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:phone_agent/features/calls/domain/call_session.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_presentation.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_session_state.dart';
import 'package:phone_agent/features/calls/presentation/pages/call_session_page.dart';
import 'package:phone_agent/features/translation/domain/translation_call_view.dart';
import 'package:phone_agent/features/translation/presentation/pages/translation_call_page.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_call_controls.dart';

Future<ByteData> pixels(
  WidgetTester tester,
  GlobalKey key,
  double ratio,
) async => (await tester.runAsync(() async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: ratio);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data;
}))!;

void main() {
  const blue = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0E1A33), Color(0xFF1A2C52)],
  );
  for (final radial in [false, true]) {
    for (final connected in [false, true]) {
      testWidgets(
        'offset background stays aligned radial=$radial connected=$connected',
        (tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final key = GlobalKey();
          Future<void> render(bool overlays) async {
            final child = Padding(
              padding: const EdgeInsets.fromLTRB(7, 39.25, 9, 17.5),
              child: overlays
                  ? FrostedScrollFrame(
                      connectSurfaces: connected,
                      fadeExtent: 200,
                      headerTint: const Color(0xCC0E1A33),
                      footerTint: const Color(0xCC1A2C52),
                      header: const SizedBox(height: 160),
                      footer: const Align(
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(height: 120),
                      ),
                      bodyBuilder: (_, __) => const SizedBox.expand(),
                    )
                  : const SizedBox.expand(),
            );
            await tester.pumpWidget(
              MaterialApp(
                home: RepaintBoundary(
                  key: key,
                  child: Scaffold(
                    body: radial
                        ? NativePageBackground(child: child)
                        : FrostedPageBackground(gradient: blue, child: child),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          }

          await render(true);
          final frame = tester.widget<FrostedScrollFrame>(
            find.byType(FrostedScrollFrame),
          );
          final edges = [
            tester.getBottomRight(find.byWidget(frame.header)).dy,
            tester.getTopLeft(find.byWidget(frame.footer)).dy,
          ];
          final actual = await pixels(tester, key, 1);
          await render(false);
          final reference = await pixels(tester, key, 1);
          for (final edge in edges) {
            for (var y = edge.round() - 4; y <= edge.round() + 4; y++) {
              for (final x in [16, 340]) {
                for (var c = 0; c < 3; c++) {
                  final i = (y * 360 + x) * 4 + c;
                  expect(
                    (actual.getUint8(i) - reference.getUint8(i)).abs(),
                    lessThanOrEqualTo(2),
                  );
                }
              }
            }
          }
        },
      );
    }
  }
  for (final alpha in [.2, .4, .8]) {
    testWidgets('page matching preserves content coverage alpha=$alpha', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      Future<void> render(bool overlays) async {
        await tester.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: key,
              child: Scaffold(
                body: FrostedPageBackground(
                  gradient: blue,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(7, 39.25, 9, 17.5),
                    child: overlays
                        ? FrostedScrollFrame(
                            sigma: 0,
                            fadeExtent: 200,
                            headerTint: const Color(0xFFFF0000)
                                .withValues(alpha: alpha),
                            footerTint: const Color(0xFFFF0000)
                                .withValues(alpha: alpha),
                            header: const SizedBox(height: 160),
                            footer: const SizedBox(height: 120),
                            bodyBuilder: (_, __) =>
                                const ColoredBox(color: Colors.white),
                          )
                        : const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await render(false);
      final reference = await pixels(tester, key, 1);
      await render(true);
      final actual = await pixels(tester, key, 1);
      final frame = tester.widget<FrostedScrollFrame>(
        find.byType(FrostedScrollFrame),
      );
      final positions = [
        tester.getBottomRight(find.byWidget(frame.header)).dy.floor() - 1,
        tester.getTopLeft(find.byWidget(frame.footer)).dy.ceil(),
      ];
      for (final y in positions) {
        for (var c = 0; c < 3; c++) {
          final i = (y * 360 + 16) * 4 + c;
          final expected = (reference.getUint8(i) * alpha + 255 * (1 - alpha))
              .round();
          expect(
            actual.getUint8(i),
            closeTo(expected, 2),
            reason: 'Aligned color must keep the original amount of list content visible',
          );
        }
      }
    });
  }

  for (final translation in [true, false]) {
    for (final ratio in [1.0, 2.75]) {
      testWidgets(
        'empty call matches page gradient translation=$translation DPR=$ratio',
        (tester) async {
          tester.view.physicalSize = Size(360 * ratio, 800 * ratio);
          tester.view.devicePixelRatio = ratio;
          addTearDown(tester.view.reset);
          final key = GlobalKey();
          const state = TranslationCallView(
            phase: TranslationPhase.translating,
          );
          final gradient = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: translation
                ? const [Color(0xFF0E1A33), Color(0xFF1A2C52)]
                : const [
                    Color(0xFF101114),
                    Color(0xFF151922),
                    Color(0xFF0B0D12),
                  ],
          );
          Future<void> render(Widget page) async {
            await tester.pumpWidget(
              MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    padding: const EdgeInsets.only(top: 24, bottom: 20),
                  ),
                  child: child!,
                ),
                home: RepaintBoundary(key: key, child: page),
              ),
            );
            await tester.pumpAndSettle();
          }

          await render(
            translation
                ? TranslationCallPage(
                    state: state,
                    target: '合成对象',
                    controls: TranslationCallControls(
                      state: state,
                      onMute: () {},
                      onSpeaker: () {},
                      onPad: () {},
                      onDigit: (_) {},
                      onHangup: () {},
                    ),
                  )
                : CallSessionPage(
                    state: CallSessionState(
                      target: CallSessionTarget(callId: 'fixture'),
                    ),
                    monitor: const CallMonitorView(),
                    modelName: '合成模型',
                    seconds: 0,
                    onMonitor: () {},
                    onHangup: () {},
                    onSource: () {},
                  ),
          );
          final frame = tester.widget<FrostedScrollFrame>(
            find.byType(FrostedScrollFrame),
          );
          final edges = [
            tester.getBottomRight(find.byWidget(frame.header)).dy,
            tester.getTopLeft(find.byWidget(frame.footer)).dy,
          ];
          final actual = await pixels(tester, key, ratio);
          await render(
            Scaffold(
              body: DecoratedBox(
                decoration: BoxDecoration(gradient: gradient),
                child: const SafeArea(child: SizedBox.expand()),
              ),
            ),
          );
          final reference = await pixels(tester, key, ratio);
          final width = (360 * ratio).round();
          var maximum = 0;
          final differences = <String>[];
          for (final edge in edges) {
            for (
              var y = (edge * ratio).round() - 4;
              y <= (edge * ratio).round() + 4;
              y++
            ) {
              for (var channel = 0; channel < 3; channel++) {
                final index = (y * width + (2 * ratio).round()) * 4 + channel;
                final difference =
                    (actual.getUint8(index) - reference.getUint8(index)).abs();
                if (difference > maximum) {
                  maximum = difference;
                }
                if (difference > 1) {
                  differences.add(
                    'y=$y/channel=$channel actual=${actual.getUint8(index)} expected=${reference.getUint8(index)}',
                  );
                }
              }
            }
          }
          // Two 8-bit compositing passes can differ by two levels at a fractional edge.
          expect(maximum, lessThanOrEqualTo(2), reason: differences.join(', '));
        },
      );
    }
  }
}
