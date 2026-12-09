import 'package:flutter/material.dart';

import '../../../core/design/native_gradient_action.dart';
import 'diy_skill_disclosure_header.dart';
import 'diy_skill_rules_text.dart';

/// A local rule candidate. Choosing an action never saves the Skill itself.
class DiySkillProposalCard extends StatefulWidget {
  const DiySkillProposalCard({
    required this.reason,
    required this.rules,
    required this.onKeep,
    required this.onAdopt,
    super.key,
  });

  final String reason, rules;
  final VoidCallback? onKeep, onAdopt;

  @override
  State<DiySkillProposalCard> createState() => _DiySkillProposalCardState();
}

class _DiySkillProposalCardState extends State<DiySkillProposalCard> {
  bool _expanded = false;

  @override
  void didUpdateWidget(DiySkillProposalCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rules != oldWidget.rules || widget.reason != oldWidget.reason) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF5F9FF),
        border: Border.all(color: const Color(0xFFBFDCFF)),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '这条要求需要你确定',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              widget.reason,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Color(0xFF47617F),
              ),
            ),
            DiySkillDisclosureHeader(
              label: '查看修改后的完整规则',
              expanded: _expanded,
              onTap: () => setState(() => _expanded = !_expanded),
            ),
            if (_expanded) ...[
              DiySkillRulesText(widget.rules),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: NativeGradientAction(
                      label: '保留原规则',
                      tone: NativeActionTone.secondary,
                      onPressed: widget.onKeep,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NativeGradientAction(
                      label: '按新要求修改',
                      onPressed: widget.onAdopt,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
