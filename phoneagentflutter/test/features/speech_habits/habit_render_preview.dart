import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class HabitRenderPreview {
  final key = GlobalKey();
  final path = Platform.environment['HABIT_UI_AUDIT_DIR'];

  bool get enabled => path != null;

  Future<void> loadFonts(WidgetTester tester) async {
    if (!enabled) return;
    await tester.runAsync(() async {
      final fonts = {
        'HabitAuditText': Platform.environment['HABIT_UI_AUDIT_FONT'],
        'MaterialIcons': Platform.environment['HABIT_UI_AUDIT_ICONS'],
      };
      for (final font in fonts.entries) {
        if (font.value case final file?) {
          await (FontLoader(font.key)
                ..addFont(File(file).readAsBytes().then(ByteData.sublistView)))
              .load();
        }
      }
    });
  }

  Future<void> capture(WidgetTester tester, String screen) async {
    if (!enabled) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      try {
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('$path/flutter-$screen.png').writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    });
  }
}
