import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/native_page_background.dart';

/// Shared SingleFlowNativeContentShell / AISingleFlowBackgroundView surface.
/// The route draws this outside SafeArea, with one origin for the entire body.
class NativeConversationBackground extends StatelessWidget {
  const NativeConversationBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final metrics = DouLayoutScope.metricsOf(context);
    final leading =
        DouLayoutScope.dataOf(context).barEdge == DouBarEdge.leading;
    const divider = BorderSide(color: Color(0x1F28303C));
    return NativePageBackground(
      douLayout: false,
      child: metrics.enabled
          ? Stack(
              fit: StackFit.passthrough,
              children: [
                if (metrics.sideRail)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: leading ? 0 : null,
                    right: leading ? null : 0,
                    width: metrics.railWidth(MediaQuery.textScalerOf(context)),
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAFBFC),
                          border: leading
                              ? const Border(right: divider)
                              : const Border(left: divider),
                        ),
                      ),
                    ),
                  ),
                child,
              ],
            )
          : child,
    );
  }
}
