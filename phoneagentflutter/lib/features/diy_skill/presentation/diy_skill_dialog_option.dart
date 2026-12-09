import 'package:flutter/material.dart';

const diySkillDialogBarrier = Color(0x6618243B);

class DiySkillDialogOption extends StatelessWidget {
  const DiySkillDialogOption({
    super.key,
    required this.title,
    required this.description,
    required this.onPressed,
    this.icon,
  });

  final String title, description;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: const Color(0xFF202936),
      padding: const EdgeInsets.all(12),
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: const BorderSide(color: Color(0xFFE1E8F1)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: Row(
      spacing: 12,
      children: [
        if (icon != null) Icon(icon, size: 22),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                title,
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                description,
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.6,
                  color: Color(0xFF607087),
                ),
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right, size: 22),
      ],
    ),
  );
}
