import 'package:flutter/material.dart';
import '../../../../core/design/dou/dou_modal_region.dart';

/// Home sheet layout only; model permissions and persistence stay in their owners.
class ShellModelSheet extends StatelessWidget {
  const ShellModelSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DouModalRegion(
    builder: (context) => Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        key: const ValueKey('home-model-sheet'),
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 500),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: child,
      ),
    ),
  );
}
