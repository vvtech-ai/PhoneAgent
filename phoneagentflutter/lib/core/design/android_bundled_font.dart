import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

/// The bundled Latin/CJK typeface for the Android Flutter app.
abstract final class AndroidBundledFont {
  static const familyName = 'PhoneAgent Noto Sans SC';
  static const _font = 'phoneagent/fonts/NotoSansSC.ttf';
  static const _license = 'phoneagent/fonts/OFL-NotoSansSC.txt';

  static Future<void>? _registration;
  static String? _family;
  static String? get family => _family;

  static Future<void> initialize() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return Future<void>.value();
    }
    return _registration ??= _load();
  }

  static Future<void> _load() async {
    try {
      final font = await rootBundle.load(_font);
      await (FontLoader(familyName)..addFont(SynchronousFuture(font))).load();
      _family = familyName;
      LicenseRegistry.addLicense(() async* {
        final license = await rootBundle.loadString(_license);
        yield LicenseEntryWithLineBreaks([familyName], license);
      });
    } on Exception catch (error) {
      debugPrint('Android bundled font unavailable: ${error.runtimeType}');
    } on FlutterError {
      debugPrint('Android bundled font asset unavailable');
    }
  }

  /// For TextPainter and RichText that do not inherit a widget text style.
  static TextStyle? apply(TextStyle? style) {
    if (_family == null || style?.fontFamily != null) {
      return style;
    }
    return (style ?? const TextStyle()).copyWith(fontFamily: _family);
  }
}
