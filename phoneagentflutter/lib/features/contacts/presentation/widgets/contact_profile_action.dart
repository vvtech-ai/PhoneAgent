import 'package:flutter/material.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';

class ContactProfileAction extends StatelessWidget {
  const ContactProfileAction({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.rail = false,
  });
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool rail;
  @override
  Widget build(BuildContext context) {
    if (rail && DouLayoutScope.dataOf(context).enabled) {
      final color = primary ? const Color(0xFF248843) : const Color(0xFF0071EB);
      return Semantics(
        container: true,
        button: true,
        enabled: onTap != null,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: Opacity(
          opacity: onTap == null ? .38 : 1,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(18),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        primary ? Icons.call_outlined : Icons.add_task_outlined,
                        color: color,
                        size: 24,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap == null ? .38 : 1,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: primary
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF34C759), Color(0xFF28A745)],
                    )
                  : null,
              color: primary ? null : const Color(0xD6FFFFFF),
              border: primary
                  ? null
                  : Border.all(color: const Color(0x143C3C43)),
            ),
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: rail ? 4 : 16,
                    vertical: 14,
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: primary ? Colors.white : const Color(0xFF111111),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
