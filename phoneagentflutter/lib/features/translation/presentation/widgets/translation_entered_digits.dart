import 'package:flutter/material.dart';

/// Displays confirmed session input; it never accumulates or sends DTMF keys.
class TranslationEnteredDigits extends StatelessWidget {
  const TranslationEnteredDigits({super.key, required this.value});
  final String value;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    reverse: true,
    child: Semantics(
      label: '已输入号码',
      liveRegion: true,
      child: Text(
        value,
        key: const ValueKey('translation-entered-digits'),
        maxLines: 1,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
