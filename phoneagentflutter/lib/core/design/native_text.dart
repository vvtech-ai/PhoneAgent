import 'package:flutter/widgets.dart';

import 'android_bundled_font.dart';
import 'android_font_weight.dart';

/// Text using the app's Android font calibration when the device supports it.
class NativeText extends StatelessWidget {
  const NativeText(
    this.data, {
    super.key,
    required this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String data;
  final TextStyle style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final local = AndroidFontWeight.apply(context, style);
    final inheritsFamily =
        local.inherit && DefaultTextStyle.of(context).style.fontFamily != null;
    return Text(
      data,
      style: inheritsFamily ? local : AndroidBundledFont.apply(local),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
