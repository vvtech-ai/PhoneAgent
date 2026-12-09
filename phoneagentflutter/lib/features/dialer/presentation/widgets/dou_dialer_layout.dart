import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_action_surface.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../calls/presentation/widgets/dou_special_frame.dart';

/// Reflows existing number entry, history, settings, and priced dial actions.
class DouDialerLayout extends StatelessWidget {
  const DouDialerLayout({
    super.key,
    required this.header,
    required this.records,
    required this.keypad,
    required this.actions,
    required this.onClose,
    this.note,
    this.translationHistory = false,
    this.showHistoryDivider = false,
  });
  final Widget header, records, keypad, actions;
  final VoidCallback onClose;
  final Widget? note;
  final bool translationHistory, showHistoryDivider;
  @override
  Widget build(BuildContext context) {
    final back = DouRailBackButton(
      buttonKey: const ValueKey('dou-dial-close'),
      label: '关闭拨号盘',
      onPressed: onClose,
    );
    return DouSpecialFrame(
      controlsOwnScroll: true,
      railBackFallback: translationHistory ? back : null,
      controls: LayoutBuilder(
        builder: (_, bounds) => Column(
          children: [
            if (!translationHistory ||
                (bounds.maxHeight >= 48 && bounds.maxWidth >= 48))
              DouRailTopActions(child: back),
            Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(primary: false, child: actions),
              ),
            ),
          ],
        ),
      ),
      content: LayoutBuilder(
        builder: (context, bounds) {
          final dou = DouLayoutScope.metricsOf(context);
          final panel = Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: LayoutBuilder(
                    builder: (context, available) {
                      if (dou.wide) {
                        return SingleChildScrollView(
                          primary: false,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: available.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [header, keypad],
                            ),
                          ),
                        );
                      }

                      // Keep a row of history reachable even when the fold or
                      // large text leaves too little room for all four key rows.
                      final historySpace = (available.maxHeight / 3).clamp(
                        0.0,
                        48.0,
                      );
                      final controlsSpace = available.maxHeight - historySpace;
                      return Column(
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: controlsSpace * .3,
                            ),
                            child: SingleChildScrollView(
                              primary: false,
                              child: Column(
                                children: [
                                  header,
                                  if (translationHistory)
                                    if (showHistoryDivider)
                                      const Divider(
                                        height: 12,
                                        thickness: 1,
                                        color: Color(0xFFE5E8EE),
                                      )
                                    else
                                      const SizedBox(height: 12),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              primary: false,
                              child: records,
                            ),
                          ),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: controlsSpace * .7,
                            ),
                            child: SingleChildScrollView(
                              primary: false,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  keypad,
                                  if (dou.sideRail && note != null)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 12,
                                        bottom: 20,
                                      ),
                                      child: note,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              if (!dou.sideRail)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: bounds.maxHeight * .45,
                  ),
                  child: SingleChildScrollView(primary: false, child: actions),
                ),
              if (dou.wide && dou.sideRail && note != null)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: bounds.maxHeight * .25,
                  ),
                  child: SingleChildScrollView(
                    primary: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      child: note,
                    ),
                  ),
                ),
            ],
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dou.wide)
                Expanded(
                  child: SingleChildScrollView(
                    primary: false,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: records,
                    ),
                  ),
                ),
              if (dou.wide && translationHistory)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: VerticalDivider(width: 1, color: Color(0xFFE5E8EE)),
                ),
              Expanded(child: panel),
            ],
          );
        },
      ),
    );
  }
}
