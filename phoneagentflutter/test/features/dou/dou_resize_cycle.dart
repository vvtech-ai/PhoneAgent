import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Resize the mounted route, rather than replacing it with a fresh page. Check
/// first-frame constraints and settled layout, then return to the caller's view.
Future<void> douResizeCycle(
  WidgetTester tester, {
  Finder? target,
  Finder? scrollable,
  String? label,
}) async {
  final originalSize = tester.view.physicalSize;
  final originalInsets = tester.view.viewInsets;
  final scale = tester.view.devicePixelRatio;
  final navigator = find.byType(Navigator).first;
  final owner = tester.state(navigator);
  final sizes = <Size>[
    const Size(960, 675),
    const Size(720, 960),
    const Size(430, 626),
    const Size(680, 430),
    const Size(430, 650),
    originalSize / scale,
  ];
  for (final size in sizes) {
    tester.view.physicalSize = size * scale;
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '$label first frame $size');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '$label settled $size');
    expect(tester.state(navigator), same(owner), reason: '$label route owner');
    if (target != null) {
      if (target.evaluate().isEmpty) {
        final list = scrollable ?? find.byType(Scrollable).first;
        final step = (tester.getSize(list).height / 2).clamp(16.0, 180.0);
        await tester.scrollUntilVisible(target, step, scrollable: list);
      }
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      var bounds = tester.getRect(target);
      final available = Rect.fromLTWH(
        0,
        0,
        size.width,
        size.height - originalInsets.bottom / scale,
      );
      final element = target.evaluate().first;
      final editor =
          element.widget is TextField || element.widget is TextFormField;
      // The editor can exceed its actual scrolling pane after a rounded
      // window inset or a fixed header reduces the keyboard viewport.
      var editorViewport = available;
      if (editor) {
        element.visitAncestorElements((ancestor) {
          if (ancestor.widget is Scrollable) {
            final box = ancestor.findRenderObject();
            if (box is RenderBox && box.hasSize) {
              editorViewport = editorViewport.intersect(
                box.localToGlobal(Offset.zero) & box.size,
              );
            }
          }
          return true;
        });
      }
      if (editor && bounds.height > editorViewport.height) {
        await Scrollable.ensureVisible(element, alignment: 1);
        await tester.pumpAndSettle();
        bounds = tester.getRect(target);
        final visible = bounds.intersect(editorViewport);
        expect(
          visible.height,
          greaterThanOrEqualTo(48),
          reason: '$label editor $size',
        );
        final point = visible.center;
        final alignment = Alignment(
          2 * (point.dx - bounds.left) / bounds.width - 1,
          2 * (point.dy - bounds.top) / bounds.height - 1,
        );
        expect(
          target.hitTestable(at: alignment),
          findsWidgets,
          reason: '$label editor hit $size',
        );
        continue;
      }
      expect(bounds.left, greaterThanOrEqualTo(0), reason: '$label left $size');
      expect(
        bounds.right,
        lessThanOrEqualTo(size.width),
        reason: '$label right $size',
      );
      expect(bounds.top, greaterThanOrEqualTo(0), reason: '$label top $size');
      expect(
        bounds.bottom,
        lessThanOrEqualTo(size.height - originalInsets.bottom / scale),
        reason: '$label bottom/keyboard $size',
      );
      expect(
        target.hitTestable(),
        findsWidgets,
        reason: '$label hit target $size',
      );
    }
  }
}
