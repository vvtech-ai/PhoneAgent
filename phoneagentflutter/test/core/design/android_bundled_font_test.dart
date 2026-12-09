import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/android_bundled_font.dart';
import 'package:phone_agent/core/design/native_app_theme.dart';
import 'package:phone_agent/core/design/native_text.dart';

void main() {
  testWidgets('Android loads once and shares the font with text layout', (
    tester,
  ) async {
    const asset = 'phoneagent/fonts/NotoSansSC.ttf';
    final bytes = File('android/app/src/main/assets/flutter_assets/$asset')
        .readAsBytesSync();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var reads = 0;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      if (const StringCodec().decodeMessage(message) != asset) return null;
      reads++;
      return ByteData.sublistView(bytes);
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await AndroidBundledFont.initialize();
      expect(AndroidBundledFont.family, isNull);
      expect(reads, 0);
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }

    await tester.runAsync(() async {
      await Future.wait([
        AndroidBundledFont.initialize(),
        AndroidBundledFont.initialize(),
      ]);
    });
    expect(reads, 1);
    const family = AndroidBundledFont.familyName;
    expect(NativeAppTheme.light().textTheme.bodyMedium!.fontFamily, family);
    expect(
      AndroidBundledFont.apply(const TextStyle(fontFamily: 'monospace'))!
          .fontFamily,
      'monospace',
    );
    const sample = '账号管理 Alice 123';
    const style = TextStyle(
      inherit: false,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: NativeAppTheme.light(),
        home: const Material(
          child: Align(child: NativeText(sample, style: style)),
        ),
      ),
    );
    final rendered = tester.getSize(find.text(sample));
    final painter = TextPainter(
      text: TextSpan(text: sample, style: AndroidBundledFont.apply(style)),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(painter.dispose);
    expect(rendered.width, closeTo(painter.width, .1));
  });
}
