import 'package:flutter/material.dart';

/// Keeps the page action reachable while the form or library scrolls.
class DiySkillFooter extends StatelessWidget {
  const DiySkillFooter({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Color(0xCCFFFFFF),
      border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}
