import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import '../data/diy_skill_repository.dart';
import 'diy_skill_disclosure_header.dart';
import 'diy_skill_rules_text.dart';

class DiyTaskConfigurationCard extends StatefulWidget {
  const DiyTaskConfigurationCard({
    required this.name,
    required this.expanded,
    required this.loading,
    required this.configuration,
    required this.onToggle,
    required this.onRetry,
    super.key,
  });

  final String name;
  final bool expanded, loading;
  final DiyTaskConfiguration? configuration;
  final VoidCallback onToggle, onRetry;

  @override
  State<DiyTaskConfigurationCard> createState() =>
      _DiyTaskConfigurationCardState();
}

class _DiyTaskConfigurationCardState extends State<DiyTaskConfigurationCard> {
  final _headerKey = GlobalKey();

  @override
  void didUpdateWidget(covariant DiyTaskConfigurationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bodyChanged =
        widget.expanded != oldWidget.expanded ||
        (widget.expanded &&
            (widget.loading != oldWidget.loading ||
                widget.configuration != oldWidget.configuration));
    if (!bodyChanged) return;
    final position = Scrollable.maybeOf(context)?.position;
    final before = _headerBounds();
    if (position == null ||
        position.axisDirection != AxisDirection.up ||
        before == null ||
        before.top >= position.viewportDimension ||
        before.bottom <= 0) {
      return;
    }

    // A reversed timeline grows the card toward the top of the screen.
    // Keep its header at the reading position while the user is at the card.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          Scrollable.maybeOf(context)?.position != position ||
          position.isScrollingNotifier.value) {
        return;
      }
      final after = _headerBounds();
      if (after == null) return;
      final pixels = (position.pixels + before.top - after.top).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((pixels - position.pixels).abs() > .5) position.jumpTo(pixels);
    });
  }

  Rect? _headerBounds() {
    final header = _headerKey.currentContext?.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(header);
    if (header is! RenderBox || !header.hasSize || viewport is! RenderBox) {
      return null;
    }
    return header.localToGlobal(Offset.zero, ancestor: viewport) & header.size;
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.configuration;
    final title = widget.name.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xA3FFFFFF),
          border: Border.fromBorderSide(BorderSide(color: Color(0xFFE3E8F1))),
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DiySkillDisclosureHeader(
              key: _headerKey,
              label: title.isEmpty ? '查看 Skill 配置' : '$title · 查看 Skill 配置',
              expanded: widget.expanded,
              compact: true,
              onTap: widget.onToggle,
            ),
            if (widget.expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: widget.loading
                    ? Semantics(
                        liveRegion: true,
                        child: const Row(
                          children: [
                            ExcludeSemantics(
                              child: SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(child: Text('正在加载 Skill 配置…')),
                          ],
                        ),
                      )
                    : value == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('配置加载失败，请重试'),
                          TextButton(
                            onPressed: widget.onRetry,
                            child: const Text('重试'),
                          ),
                        ],
                      )
                    : _TaskRules(value),
              ),
          ],
        ),
      ),
    );
  }
}

class _TaskRules extends StatelessWidget {
  const _TaskRules(this.configuration);

  final DiyTaskConfiguration configuration;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Skill 规则', style: _heading),
      const SizedBox(height: 7),
      DiySkillRulesText(configuration.rules, compact: true),
      if (configuration.adoptedChanges.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Text('本次已确认的调整', style: _heading),
        const SizedBox(height: 7),
        SelectableText(
          configuration.adoptedChanges.join('\n'),
          style: const TextStyle(
            fontSize: 12,
            height: 1.7,
            color: Color(0xFF4A5568),
          ),
        ),
      ],
    ],
  );

  static const _heading = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: Color(0xFF252E3C),
  );
}
