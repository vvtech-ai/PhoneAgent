import 'android_bundled_font.dart';
import 'native_text.dart';
import 'native_tooltip_semantics.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// AssistantBackTitleBar / AISettingsPageHeader. The parent owns SafeArea.
class NativeDetailHeader extends StatelessWidget {
  const NativeDetailHeader({
    super.key,
    required this.title,
    required this.onBack,
    this.showBack = true,
    this.backLabel = '返回',
    this.backKey,
    this.trailing,
    this.wrapTitle = false,
    this.wrapTrailing = false,
    this.color = const Color(0xFF111111),
  });
  final String title;
  final VoidCallback? onBack;
  final bool showBack;
  final String backLabel;
  final Key? backKey;
  final Widget? trailing;
  final bool wrapTitle;
  final bool wrapTrailing;
  final Color color;

  static double heightFor(TextScaler textScaler) =>
      16 + (textScaler.scale(28) * 40 / 28).clamp(40.0, double.infinity);

  // Flutter 3.47 selects an iOS w800 face whose “管” glyph is damaged on iOS 27.
  // Select the intact w700 face, then request the original visual weight axis.
  static bool get _iosTitleWeightCompat =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  TextStyle _backGlyphStyle(ThemeData theme) {
    final bundledAndroid =
        theme.platform == TargetPlatform.android &&
        theme.textTheme.bodyMedium?.fontFamily == AndroidBundledFont.familyName;
    return TextStyle(
      fontFamily: bundledAndroid ? 'sans-serif' : null,
      fontSize: 30,
      height: 1,
      fontWeight: bundledAndroid ? FontWeight.w600 : FontWeight.w700,
      color: color,
    );
  }

  void _back(BuildContext context) {
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    onBack?.call();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Stack(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Row(
            children: [
              const SizedBox(width: 28, height: 40),
              Expanded(
                child: Semantics(
                  header: true,
                  child: NativeText(
                    title,
                    maxLines: wrapTitle ? null : 1,
                    overflow: wrapTitle
                        ? TextOverflow.clip
                        : TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 28,
                      height: 40 / 28,
                      letterSpacing: 0,
                      fontWeight: _iosTitleWeightCompat
                          ? FontWeight.w700
                          : FontWeight.w800,
                      fontVariations: _iosTitleWeightCompat
                          ? const [FontVariation('wght', 800)]
                          : null,
                      color: color,
                    ),
                  ),
                ),
              ),
              if (trailing == null)
                const SizedBox(width: 40, height: 40)
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth:
                        (constraints.maxWidth - 64).clamp(0, double.infinity) /
                        2,
                    maxHeight: heightFor(MediaQuery.textScalerOf(context)) - 16,
                  ),
                  child: wrapTrailing
                      ? SingleChildScrollView(
                          primary: false,
                          child: TextButtonTheme(
                            data: TextButtonThemeData(
                              style:
                                  (TextButtonTheme.of(context).style ??
                                          const ButtonStyle())
                                      .copyWith(
                                        padding: const WidgetStatePropertyAll(
                                          EdgeInsets.symmetric(horizontal: 8),
                                        ),
                                        minimumSize:
                                            const WidgetStatePropertyAll(
                                              Size(40, 40),
                                            ),
                                      ),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: trailing is Row
                                  ? (trailing! as Row).children
                                  : [trailing!],
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: trailing,
                        ),
                ),
            ],
          ),
        ),
        if (showBack)
          Positioned(
            left: 8,
            top: 4,
            width: 48,
            bottom: 4,
            child: Center(
              child: SizedBox.square(
                dimension: 48,
                child: Semantics(
                  container: true,
                  button: true,
                  enabled: onBack != null,
                  label: backLabel,
                  onTap: onBack == null ? null : () => _back(context),
                  excludeSemantics: true,
                  child: NativeTooltipSemantics(
                    child: IconButton(
                      key: backKey,
                      tooltip: backLabel,
                      padding: EdgeInsets.zero,
                      onPressed: onBack == null ? null : () => _back(context),
                      icon: Transform.translate(
                        offset: const Offset(0, -2),
                        child: Text(
                          '‹',
                          textScaler: TextScaler.noScaling,
                          style: _backGlyphStyle(Theme.of(context)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
