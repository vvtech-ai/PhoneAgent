import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/native_app_theme.dart';

// Captured with Flutter 3.32.0 at the sourceHead recorded in the fixture.
// This is a token/interaction baseline, not a substitute for device screenshots.
void main() {
  final baseline = jsonDecode(
    File('test/fixtures/flutter_332_app_theme.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  test('preserves every effective application color from the old SDK', () {
    final scheme = NativeAppTheme.light().colorScheme;
    final colors = <String, int>{
      'primary': scheme.primary.toARGB32(),
      'onPrimary': scheme.onPrimary.toARGB32(),
      'primaryContainer': scheme.primaryContainer.toARGB32(),
      'onPrimaryContainer': scheme.onPrimaryContainer.toARGB32(),
      'primaryFixed': scheme.primaryFixed.toARGB32(),
      'primaryFixedDim': scheme.primaryFixedDim.toARGB32(),
      'onPrimaryFixed': scheme.onPrimaryFixed.toARGB32(),
      'onPrimaryFixedVariant': scheme.onPrimaryFixedVariant.toARGB32(),
      'secondary': scheme.secondary.toARGB32(),
      'onSecondary': scheme.onSecondary.toARGB32(),
      'secondaryContainer': scheme.secondaryContainer.toARGB32(),
      'onSecondaryContainer': scheme.onSecondaryContainer.toARGB32(),
      'secondaryFixed': scheme.secondaryFixed.toARGB32(),
      'secondaryFixedDim': scheme.secondaryFixedDim.toARGB32(),
      'onSecondaryFixed': scheme.onSecondaryFixed.toARGB32(),
      'onSecondaryFixedVariant': scheme.onSecondaryFixedVariant.toARGB32(),
      'tertiary': scheme.tertiary.toARGB32(),
      'onTertiary': scheme.onTertiary.toARGB32(),
      'tertiaryContainer': scheme.tertiaryContainer.toARGB32(),
      'onTertiaryContainer': scheme.onTertiaryContainer.toARGB32(),
      'tertiaryFixed': scheme.tertiaryFixed.toARGB32(),
      'tertiaryFixedDim': scheme.tertiaryFixedDim.toARGB32(),
      'onTertiaryFixed': scheme.onTertiaryFixed.toARGB32(),
      'onTertiaryFixedVariant': scheme.onTertiaryFixedVariant.toARGB32(),
      'error': scheme.error.toARGB32(),
      'onError': scheme.onError.toARGB32(),
      'errorContainer': scheme.errorContainer.toARGB32(),
      'onErrorContainer': scheme.onErrorContainer.toARGB32(),
      'surface': scheme.surface.toARGB32(),
      'onSurface': scheme.onSurface.toARGB32(),
      'surfaceDim': scheme.surfaceDim.toARGB32(),
      'surfaceBright': scheme.surfaceBright.toARGB32(),
      'surfaceContainerLowest': scheme.surfaceContainerLowest.toARGB32(),
      'surfaceContainerLow': scheme.surfaceContainerLow.toARGB32(),
      'surfaceContainer': scheme.surfaceContainer.toARGB32(),
      'surfaceContainerHigh': scheme.surfaceContainerHigh.toARGB32(),
      'surfaceContainerHighest': scheme.surfaceContainerHighest.toARGB32(),
      'onSurfaceVariant': scheme.onSurfaceVariant.toARGB32(),
      'outline': scheme.outline.toARGB32(),
      'outlineVariant': scheme.outlineVariant.toARGB32(),
      'shadow': scheme.shadow.toARGB32(),
      'scrim': scheme.scrim.toARGB32(),
      'inverseSurface': scheme.inverseSurface.toARGB32(),
      'onInverseSurface': scheme.onInverseSurface.toARGB32(),
      'inversePrimary': scheme.inversePrimary.toARGB32(),
      'surfaceTint': scheme.surfaceTint.toARGB32(),
    };
    expect(colors, baseline['colors']);
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'preserves resolved type and route behavior on ${platform.name}',
      (tester) async {
        late ThemeData theme;
        late BuildContext host;
        await tester.pumpWidget(
          MaterialApp(
            theme: NativeAppTheme.light(platform: platform),
            home: Builder(
              builder: (context) {
                host = context;
                theme = Theme.of(context);
                return const SizedBox();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        final expected = baseline[platform.name] as Map<String, dynamic>;
        expect(
          theme.pageTransitionsTheme.builders[platform].runtimeType.toString(),
          expected['transition'],
        );
        final text = <String, dynamic>{
          'displayLarge': {
            'size': theme.textTheme.displayLarge!.fontSize,
            'height': theme.textTheme.displayLarge!.height,
            'weight': theme.textTheme.displayLarge!.fontWeight?.value,
            'spacing': theme.textTheme.displayLarge!.letterSpacing,
            'font': theme.textTheme.displayLarge!.fontFamily,
            'color': theme.textTheme.displayLarge!.color?.toARGB32(),
          },
          'displayMedium': {
            'size': theme.textTheme.displayMedium!.fontSize,
            'height': theme.textTheme.displayMedium!.height,
            'weight': theme.textTheme.displayMedium!.fontWeight?.value,
            'spacing': theme.textTheme.displayMedium!.letterSpacing,
            'font': theme.textTheme.displayMedium!.fontFamily,
            'color': theme.textTheme.displayMedium!.color?.toARGB32(),
          },
          'displaySmall': {
            'size': theme.textTheme.displaySmall!.fontSize,
            'height': theme.textTheme.displaySmall!.height,
            'weight': theme.textTheme.displaySmall!.fontWeight?.value,
            'spacing': theme.textTheme.displaySmall!.letterSpacing,
            'font': theme.textTheme.displaySmall!.fontFamily,
            'color': theme.textTheme.displaySmall!.color?.toARGB32(),
          },
          'headlineLarge': {
            'size': theme.textTheme.headlineLarge!.fontSize,
            'height': theme.textTheme.headlineLarge!.height,
            'weight': theme.textTheme.headlineLarge!.fontWeight?.value,
            'spacing': theme.textTheme.headlineLarge!.letterSpacing,
            'font': theme.textTheme.headlineLarge!.fontFamily,
            'color': theme.textTheme.headlineLarge!.color?.toARGB32(),
          },
          'headlineMedium': {
            'size': theme.textTheme.headlineMedium!.fontSize,
            'height': theme.textTheme.headlineMedium!.height,
            'weight': theme.textTheme.headlineMedium!.fontWeight?.value,
            'spacing': theme.textTheme.headlineMedium!.letterSpacing,
            'font': theme.textTheme.headlineMedium!.fontFamily,
            'color': theme.textTheme.headlineMedium!.color?.toARGB32(),
          },
          'headlineSmall': {
            'size': theme.textTheme.headlineSmall!.fontSize,
            'height': theme.textTheme.headlineSmall!.height,
            'weight': theme.textTheme.headlineSmall!.fontWeight?.value,
            'spacing': theme.textTheme.headlineSmall!.letterSpacing,
            'font': theme.textTheme.headlineSmall!.fontFamily,
            'color': theme.textTheme.headlineSmall!.color?.toARGB32(),
          },
          'titleLarge': {
            'size': theme.textTheme.titleLarge!.fontSize,
            'height': theme.textTheme.titleLarge!.height,
            'weight': theme.textTheme.titleLarge!.fontWeight?.value,
            'spacing': theme.textTheme.titleLarge!.letterSpacing,
            'font': theme.textTheme.titleLarge!.fontFamily,
            'color': theme.textTheme.titleLarge!.color?.toARGB32(),
          },
          'titleMedium': {
            'size': theme.textTheme.titleMedium!.fontSize,
            'height': theme.textTheme.titleMedium!.height,
            'weight': theme.textTheme.titleMedium!.fontWeight?.value,
            'spacing': theme.textTheme.titleMedium!.letterSpacing,
            'font': theme.textTheme.titleMedium!.fontFamily,
            'color': theme.textTheme.titleMedium!.color?.toARGB32(),
          },
          'titleSmall': {
            'size': theme.textTheme.titleSmall!.fontSize,
            'height': theme.textTheme.titleSmall!.height,
            'weight': theme.textTheme.titleSmall!.fontWeight?.value,
            'spacing': theme.textTheme.titleSmall!.letterSpacing,
            'font': theme.textTheme.titleSmall!.fontFamily,
            'color': theme.textTheme.titleSmall!.color?.toARGB32(),
          },
          'bodyLarge': {
            'size': theme.textTheme.bodyLarge!.fontSize,
            'height': theme.textTheme.bodyLarge!.height,
            'weight': theme.textTheme.bodyLarge!.fontWeight?.value,
            'spacing': theme.textTheme.bodyLarge!.letterSpacing,
            'font': theme.textTheme.bodyLarge!.fontFamily,
            'color': theme.textTheme.bodyLarge!.color?.toARGB32(),
          },
          'bodyMedium': {
            'size': theme.textTheme.bodyMedium!.fontSize,
            'height': theme.textTheme.bodyMedium!.height,
            'weight': theme.textTheme.bodyMedium!.fontWeight?.value,
            'spacing': theme.textTheme.bodyMedium!.letterSpacing,
            'font': theme.textTheme.bodyMedium!.fontFamily,
            'color': theme.textTheme.bodyMedium!.color?.toARGB32(),
          },
          'bodySmall': {
            'size': theme.textTheme.bodySmall!.fontSize,
            'height': theme.textTheme.bodySmall!.height,
            'weight': theme.textTheme.bodySmall!.fontWeight?.value,
            'spacing': theme.textTheme.bodySmall!.letterSpacing,
            'font': theme.textTheme.bodySmall!.fontFamily,
            'color': theme.textTheme.bodySmall!.color?.toARGB32(),
          },
          'labelLarge': {
            'size': theme.textTheme.labelLarge!.fontSize,
            'height': theme.textTheme.labelLarge!.height,
            'weight': theme.textTheme.labelLarge!.fontWeight?.value,
            'spacing': theme.textTheme.labelLarge!.letterSpacing,
            'font': theme.textTheme.labelLarge!.fontFamily,
            'color': theme.textTheme.labelLarge!.color?.toARGB32(),
          },
          'labelMedium': {
            'size': theme.textTheme.labelMedium!.fontSize,
            'height': theme.textTheme.labelMedium!.height,
            'weight': theme.textTheme.labelMedium!.fontWeight?.value,
            'spacing': theme.textTheme.labelMedium!.letterSpacing,
            'font': theme.textTheme.labelMedium!.fontFamily,
            'color': theme.textTheme.labelMedium!.color?.toARGB32(),
          },
          'labelSmall': {
            'size': theme.textTheme.labelSmall!.fontSize,
            'height': theme.textTheme.labelSmall!.height,
            'weight': theme.textTheme.labelSmall!.fontWeight?.value,
            'spacing': theme.textTheme.labelSmall!.letterSpacing,
            'font': theme.textTheme.labelSmall!.fontFamily,
            'color': theme.textTheme.labelSmall!.color?.toARGB32(),
          },
        };
        expect(text, expected['text']);
        final route = MaterialPageRoute<void>(builder: (_) => const SizedBox());
        final popped = Navigator.of(host).push(route);
        await tester.pump();
        expect(route.transitionDuration.inMilliseconds, expected['forwardMs']);
        expect(
          route.reverseTransitionDuration.inMilliseconds,
          expected['reverseMs'],
        );
        Navigator.of(host).pop();
        await tester.pumpAndSettle();
        await popped;
      },
    );
  }
}
