import 'package:flutter/material.dart';

import '../domain/diy_skill_rules.dart';

class DiySkillRulesText extends StatelessWidget {
  const DiySkillRulesText(this.rules, {this.compact = false, super.key});

  final String rules;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final lines = normalizeDiyRules(rules).split('\n');
    return SelectableText.rich(
      TextSpan(
        children: [
          for (var i = 0; i < lines.length; i++)
            TextSpan(
              text: i == lines.length - 1 ? lines[i] : '${lines[i]}\n',
              style:
                  lines[i] == diyPreparationHeading ||
                      lines[i] == diyCallHeading
                  ? TextStyle(
                      fontSize: compact ? 12 : 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF26384E),
                    )
                  : null,
            ),
        ],
      ),
      style: TextStyle(
        fontSize: compact ? 12 : 15,
        fontWeight: FontWeight.w400,
        height: compact ? 1.7 : 1.85,
        letterSpacing: 0,
        color: compact ? const Color(0xFF4A5568) : const Color(0xFF202936),
      ),
    );
  }
}
