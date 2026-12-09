import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/dou/dou_action_surface.dart';
import '../../../../core/design/shell_tokens.dart';
import 'floating_navigation.dart';

/// DOU presentation of the existing four tabs, with no extra dialing entry.
class DouShellNavigation extends StatelessWidget {
  const DouShellNavigation({
    super.key,
    required this.selected,
    required this.onSelected,
    this.taskBadgeCount = 0,
  });

  final int selected, taskBadgeCount;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final side = DouLayoutScope.metricsOf(context).sideRail;
    final tabs = [
      for (var i = 0; i < 4; i++)
        _tab(context, i, const ['首页', '联系人', '任务', '设置'][i]),
    ];
    if (side) {
      return Padding(
        key: const ValueKey('dou-side-navigation'),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: DouActionSurface(
          borderRadius: BorderRadius.circular(40),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: tabs),
        ),
      );
    }
    final font = MediaQuery.textScalerOf(context).scale(10);
    return SizedBox(
      key: const ValueKey('dou-bottom-navigation'),
      height: FloatingNavigation.contentInset(context),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 18),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 4 * math.max(64, font * 3 + 24) + 32,
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              decoration: BoxDecoration(
                color: const Color(0xE6F8F8FA),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: const Color(0xD6FFFFFF)),
                boxShadow: const [ShellTokens.softShadow],
              ),
              child: Row(
                children: [for (final tab in tabs) Expanded(child: tab)],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int index, String label) {
    final badge = index == 2 ? taskBadgeCount : 0;
    final badgeHeight = MediaQuery.textScalerOf(context).scale(10) * 1.6;
    final color = selected == index ? ShellTokens.accent : ShellTokens.muted;
    return Semantics(
      container: true,
      selected: selected == index,
      button: true,
      enabled: true,
      label: badge > 0 ? '$label，$badge 条未读通知' : label,
      onTap: () => onSelected(index),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('tab-$index'),
          onTap: () => onSelected(index),
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 20,
                    height: math.max(20, badgeHeight),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        SvgPicture.asset(
                          'assets/images/shell/shell_${index + 3}.svg',
                          width: 20,
                          height: 20,
                          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                        ),
                        if (badge > 0)
                          Positioned(
                            right: -8,
                            top: -badgeHeight / 2 + 2,
                            child: Container(
                              key: const ValueKey('task-unread-badge'),
                              constraints: BoxConstraints(
                                minWidth: badgeHeight,
                                minHeight: badgeHeight,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(
                                  badgeHeight / 2,
                                ),
                              ),
                              child: Text(
                                '${badge.clamp(1, 99)}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  height: 1.6,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: color,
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
