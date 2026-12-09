import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/frosted_scroll_frame.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_dtmf_pad.dart';

import '../../support/frosted_call_fixtures.dart';

void main() {
  testWidgets('frosted bands become opaque 80 pixels from the list boundary', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 100,
              height: 400,
              child: FrostedScrollFrame(
                sigma: 0,
                header: const SizedBox(height: 160),
                footer: const SizedBox(height: 160),
                bodyBuilder: (_, __) => const ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      int red(int y) => bytes.getUint8((y * 100 + 50) * 4);
      expect(red(0), lessThanOrEqualTo(20));
      // Header ends at160, footer begins at240. Each fade must finish 80px
      // from those list-facing boundaries and stay solid beyond the finish.
      expect(red(80), lessThanOrEqualTo(20));
      expect(red(120), inInclusiveRange(70, 110));
      expect(red(159), inInclusiveRange(150, 170));
      expect(red(200), 255);
      expect(red(240), inInclusiveRange(150, 170));
      expect(red(280), inInclusiveRange(70, 110));
      expect(red(320), lessThanOrEqualTo(20));
      expect(red(399), lessThanOrEqualTo(20));
      for (var distance = 1; distance < 80; distance++) {
        expect(red(159 - distance), lessThanOrEqualTo(red(160 - distance)));
        expect(red(240 + distance), lessThanOrEqualTo(red(239 + distance)));
      }
      image.dispose();
    });
  });

  for (final ratio in [1.0, 2.75, 3.0]) {
    testWidgets('connected glass has no pixel seam at DPR $ratio', (
      tester,
    ) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 100,
                height: 400,
                child: FrostedScrollFrame(
                  connectSurfaces: true,
                  fadeExtent: 200,
                  headerTint: const Color(0xCC0E1A33),
                  footerTint: const Color(0xCC1A2C52),
                  header: const SizedBox(height: 143.8),
                  footer: const Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(height: 100),
                  ),
                  bodyBuilder: (_, __) => const ColoredBox(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: ratio);
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        int channel(int y, int c) =>
            bytes.getUint8((y * image.width + image.width ~/ 2) * 4 + c);
        final join = (143.8 * ratio).round();
        for (var y = join - 8; y <= join + 8; y++) {
          for (var c = 0; c < 3; c++) {
            expect(
              (channel(y, c) - channel(y - 1, c)).abs(),
              lessThanOrEqualTo(2),
              reason:
                  'Continuous glass cannot expose a light or dark stripe at row $y/channel $c',
            );
          }
        }
        image.dispose();
      });
    });
  }

  testWidgets('initial measurement preserves a pressed foreground control', (
    tester,
  ) async {
    var presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FrostedScrollFrame(
            header: const SizedBox(height: 80),
            footer: SizedBox(
              height: 80,
              child: TextButton(
                onPressed: () => presses++,
                child: const Text('操作'),
              ),
            ),
            bodyBuilder: (_, __) => const SizedBox.expand(),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('操作')),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      presses,
      1,
      reason:
          'Mounting the measured body must not replace a pressed header/footer',
    );
  });

  testWidgets('foreground resizing preserves the one scrolling body', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var headerHeight = 80.0;
    var footerHeight = 70.0;
    var presses = 0;
    late StateSetter resize;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            resize = setState;
            return Scaffold(
              body: FrostedScrollFrame(
                header: SizedBox(height: headerHeight),
                footer: SizedBox(
                  height: footerHeight,
                  child: Center(
                    child: TextButton(
                      onPressed: () => presses++,
                      child: const Text('前景操作'),
                    ),
                  ),
                ),
                bodyBuilder: (context, padding) => ListView(
                  controller: controller,
                  padding: padding,
                  children: List.generate(
                    20,
                    (_) => const SizedBox(height: 60),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    controller.jumpTo(220);
    await tester.pump();
    await tester.dragFrom(const Offset(200, 40), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(220));
    final draggedOffset = controller.offset;
    resize(() {
      headerHeight = 150;
      footerHeight = 90;
    });
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      ),
      same(state),
    );
    expect(controller.positions, hasLength(1));
    expect(controller.offset, draggedOffset);
    await tester.tap(find.text('前景操作'));
    expect(presses, 1);
    expect(
      tester.widget<ListView>(find.byType(ListView)).padding,
      const EdgeInsets.only(top: 150, bottom: 90),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'production call scrolls behind fixed frosted regions with clear ends',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: CallSessionFixture()));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(find.byType(ListView), findsOneWidget);
      final viewport = tester.getRect(find.byType(ListView));
      final model = tester.getRect(find.text('Seeduplex V3 · 视觉回归'));
      final controls = tester.getRect(find.byKey(const ValueKey('call-挂断')));
      expect(viewport.top, lessThan(model.bottom));
      expect(viewport.bottom, greaterThan(controls.top));
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      final first = find.byWidgetPredicate(
        (w) => w is Text && (w.data?.startsWith('第1条示例：') ?? false),
      );
      final last = find.byWidgetPredicate(
        (w) => w is Text && (w.data?.startsWith('第20条示例：') ?? false),
      );
      // The last row starts in the clear band, above all bottom controls.
      expect(tester.getBottomRight(last).dy, lessThan(controls.top));
      scroll.position.jumpTo(0);
      await tester.pumpAndSettle();
      final status = tester.getRect(find.text('已接通 00:52'));
      final frame = tester.widget<FrostedScrollFrame>(
        find.byType(FrostedScrollFrame),
      );
      final headerBounds = tester.getRect(find.byWidget(frame.header));
      final footerBounds = tester.getRect(find.byWidget(frame.footer));
      expect(
        headerBounds.bottom - status.bottom,
        closeTo(controls.top - footerBounds.top, .5),
        reason: 'Space below status should match space above controls',
      );
      expect(tester.getTopLeft(first).dy, greaterThan(status.bottom));
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(0));
      expect(tester.getRect(find.text('Seeduplex V3 · 视觉回归')), model);
      expect(tester.getRect(find.byKey(const ValueKey('call-挂断'))), controls);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'production translation shares the overlay and keeps its controls',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: TranslationCallFixture()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FrostedScrollFrame), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(find.byType(ListView), findsOneWidget);
      final viewport = tester.getRect(find.byType(ListView));
      final identity = tester.getRect(find.text('测试翻译通话'));
      final mute = find.byKey(const ValueKey('translation-control-静音'));
      final pad = find.byKey(const ValueKey('translation-control-拨号盘'));
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(viewport.top, lessThan(identity.top));
      expect(viewport.bottom, greaterThan(tester.getTopLeft(mute).dy));
      expect(scroll.position.pixels, 0);
      expect(
        tester.getBottomRight(find.byKey(const ValueKey('peer:fixture-19'))).dy,
        lessThan(tester.getTopLeft(mute).dy),
      );
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pumpAndSettle();
      final offset = scroll.position.pixels;
      expect(offset, greaterThan(0));
      await tester.tap(mute);
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, offset);
      expect(find.byType(TranslationDtmfPad), findsNothing);
      await tester.tap(pad);
      await tester.pumpAndSettle();
      expect(find.byType(TranslationDtmfPad), findsOneWidget);
      var frame = tester.widget<FrostedScrollFrame>(
        find.byType(FrostedScrollFrame),
      );
      expect(
        tester.getTopLeft(find.byWidget(frame.footer)).dy,
        closeTo(tester.getBottomRight(find.byWidget(frame.header)).dy, .1),
        reason: 'Expanded lower glass must meet the upper glass',
      );
      final keyboard = tester.getRect(find.byType(TranslationDtmfPad));
      final page = tester.getRect(find.byType(FrostedScrollFrame));
      expect(keyboard.left, closeTo(page.left + 16, .1));
      expect(keyboard.right, closeTo(page.right - 16, .1));
      expect(
        keyboard.height,
        lessThan(300),
        reason: 'The keypad keeps its natural proportions instead of filling the panel',
      );
      final one = find.byKey(const ValueKey('translation-dtmf-1'));
      expect(tester.getSize(one).width, closeTo((page.width - 32) / 3, .1));
      expect(tester.getSize(one).height, greaterThan(42));
      expect(
        tester.widget<Text>(find.text('1')).style!.fontSize,
        greaterThan(21),
      );
      await tester.tap(one);
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ),
        ),
        same(scroll),
      );
      expect(scroll.position.pixels, offset);
      await tester.dragFrom(
        Offset(page.right - 2, keyboard.top - 3),
        const Offset(0, 80),
      );
      await tester.pumpAndSettle();
      expect(
        scroll.position.pixels,
        offset,
        reason: 'Covered captions cannot receive drag gestures',
      );
      await tester.tap(pad);
      await tester.pumpAndSettle();
      expect(find.byType(TranslationDtmfPad), findsNothing);
      frame = tester.widget<FrostedScrollFrame>(
        find.byType(FrostedScrollFrame),
      );
      expect(
        tester.getTopLeft(find.byWidget(frame.footer)).dy,
        greaterThan(tester.getBottomRight(find.byWidget(frame.header)).dy),
      );
      expect(scroll.position.pixels, offset);
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('local:fixture-0'))).dy,
        greaterThan(tester.getBottomRight(find.text('00:52')).dy),
      );
      expect(tester.getRect(find.text('测试翻译通话')), identity);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('production entered digits occupy the space above the keypad', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TranslationCallFixture()));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('translation-control-拨号盘'));
    final display = find.byKey(const ValueKey('translation-entered-digits'));
    expect(display, findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final keyboard = tester.getRect(find.byType(TranslationDtmfPad));
    for (final digit in ['1', '2', '*', '#']) {
      await tester.tap(find.byKey(ValueKey('translation-dtmf-$digit')));
      await tester.pumpAndSettle();
    }
    expect(display, findsOneWidget);
    final text = tester.widget<Text>(display);
    expect(text.data, '12*#');
    expect(text.style!.color, Colors.white);
    expect(text.style!.fontWeight, FontWeight.w600);
    final bounds = tester.getRect(display);
    final frame = tester.widget<FrostedScrollFrame>(
      find.byType(FrostedScrollFrame),
    );
    expect(
      bounds.top,
      greaterThan(tester.getBottomRight(find.byWidget(frame.header)).dy),
    );
    expect(bounds.bottom, lessThan(keyboard.top));
    expect(bounds.center.dx, closeTo(keyboard.center.dx, .1));
    expect(
      tester.getRect(find.byType(TranslationDtmfPad)),
      keyboard,
      reason: 'Input must use the blank space without moving or stretching the keypad',
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(display, findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(display).data, '12*#');
    for (var i = 0; i < 30; i++) {
      await tester.tap(find.byKey(const ValueKey('translation-dtmf-8')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(display).data, "12*#${'8' * 30}");
    expect(tester.getRect(find.byType(TranslationDtmfPad)), keyboard);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short translation page keeps the keypad usable', (tester) async {
    tester.view.physicalSize = const Size(320, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TranslationCallFixture()));
    await tester.pumpAndSettle();
    expect(find.byType(FrostedScrollFrame), findsOneWidget);
    final pad = find.byKey(const ValueKey('translation-control-拨号盘'));
    await tester.tap(pad);
    await tester.pumpAndSettle();
    expect(find.byType(TranslationDtmfPad), findsOneWidget);
    expect(find.byType(FrostedScrollFrame), findsOneWidget);
    final frame = tester.widget<FrostedScrollFrame>(
      find.byType(FrostedScrollFrame),
    );
    expect(
      tester.getTopLeft(find.byWidget(frame.footer)).dy,
      closeTo(tester.getBottomRight(find.byWidget(frame.header)).dy, .1),
    );
    expect(tester.getSize(find.byType(TranslationDtmfPad)).width, 288);
    final one = find.byKey(const ValueKey('translation-dtmf-1'));
    await tester.ensureVisible(one);
    await tester.pumpAndSettle();
    await tester.tap(one);
    await tester.pumpAndSettle();
    final display = find.byKey(const ValueKey('translation-entered-digits'));
    await tester.ensureVisible(display);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(display).data, '1');
    final viewport = tester.getRect(find.byType(FrostedScrollFrame));
    expect(tester.getRect(display).top, greaterThanOrEqualTo(viewport.top));
    expect(tester.getRect(display).bottom, lessThanOrEqualTo(viewport.bottom));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(pad);
    await tester.tap(pad);
    await tester.pumpAndSettle();
    expect(find.byType(FrostedScrollFrame), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
