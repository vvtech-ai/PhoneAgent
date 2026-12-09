import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import 'dou_special_frame.dart';

/// Keeps transcript owners in fixed slots while pane/control geometry reflows.
class DouCallLayout extends StatelessWidget {
  const DouCallLayout({
    super.key,
    required this.identity,
    required this.transcript,
    required this.controls,
    required this.notice,
    this.controlsOwnScroll = false,
    this.contentPadding = EdgeInsets.zero,
  });
  final Widget identity, transcript, controls, notice;
  final bool controlsOwnScroll;
  final EdgeInsets contentPadding;
  @override
  Widget build(BuildContext context) => DouSpecialFrame(
    bottomControls: true,
    controlsOwnScroll: controlsOwnScroll,
    controls: controls,
    content: Padding(
      padding: contentPadding,
      child: Column(
        children: [
          Expanded(
            child: Builder(
              builder: (context) => CustomMultiChildLayout(
                delegate: _CallPanels(
                  wide: DouLayoutScope.metricsOf(context).wide,
                ),
                children: [
                  LayoutId(
                    id: _Slot.identity,
                    child: SingleChildScrollView(
                      primary: false,
                      child: identity,
                    ),
                  ),
                  LayoutId(id: _Slot.transcript, child: transcript),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          notice,
        ],
      ),
    ),
  );
}

enum _Slot { identity, transcript }

class _CallPanels extends MultiChildLayoutDelegate {
  _CallPanels({required this.wide});
  final bool wide;
  @override
  void performLayout(Size size) {
    final identityWidth = wide ? size.width * .38 : size.width;
    final identity = layoutChild(
      _Slot.identity,
      BoxConstraints(
        minWidth: identityWidth,
        maxWidth: identityWidth,
        maxHeight: wide ? size.height : size.height * .42,
      ),
    );
    positionChild(_Slot.identity, Offset.zero);
    final left = wide ? identityWidth + 16 : 0.0;
    final top = wide ? 0.0 : identity.height + 8;
    layoutChild(
      _Slot.transcript,
      BoxConstraints.tight(
        Size(
          (size.width - left).clamp(0.0, size.width),
          (size.height - top).clamp(0.0, size.height),
        ),
      ),
    );
    positionChild(_Slot.transcript, Offset(left, top));
  }

  @override
  bool shouldRelayout(_CallPanels old) => wide != old.wide;
}
