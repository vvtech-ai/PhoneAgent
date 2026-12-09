import 'package:flutter/material.dart';

class DiySkillDisclosureHeader extends StatelessWidget {
  const DiySkillDisclosureHeader({
    required this.label,
    required this.expanded,
    required this.onTap,
    this.compact = false,
    super.key,
  });

  final String label;
  final bool expanded, compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = compact
        ? const Color(0xFF4A5568)
        : theme.colorScheme.onSurfaceVariant;
    final arrow = compact
        ? (expanded ? Icons.arrow_drop_down : Icons.arrow_right)
        : (expanded ? Icons.expand_more : Icons.chevron_right);
    return Semantics(
      expanded: expanded,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(compact ? 16 : 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 14 : 16,
                vertical: 8,
              ),
              child: Row(
                spacing: compact ? 4 : 8,
                children: [
                  Icon(arrow, size: compact ? 14 : 18, color: color),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: color,
                        fontSize: compact ? 12 : null,
                        height: compact ? 1.5 : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
