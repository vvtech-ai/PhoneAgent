import 'package:flutter/material.dart';

class NativeHeaderSaveButton extends StatelessWidget {
  const NativeHeaderSaveButton({
    super.key,
    required this.onPressed,
    this.label = '保存',
  });

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: SizedBox(
      height: 38,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF1473FF),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFE7EAF0),
          disabledForegroundColor: const Color(0xFFABB2BF),
          minimumSize: const Size(64, 38),
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: ((38 - MediaQuery.textScalerOf(context).scale(14)) / 2)
                .clamp(0.0, 8.0),
          ),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            height: 1,
          ),
        ),
      ),
    ),
  );
}
