import 'package:flutter/material.dart';
import 'dou_conversation_section.dart';

/// The input floats over a stable DOU scroll viewport. Its measured height is
/// tail padding, so the last message can scroll clear of the existing controls.
class DouConversationBody extends StatefulWidget {
  const DouConversationBody({
    super.key,
    required this.timelineBuilder,
    required this.composer,
    required this.maxComposerHeight,
  });
  final Widget Function(double bottomInset) timelineBuilder;
  final Widget composer;
  final double maxComposerHeight;

  @override
  State<DouConversationBody> createState() => _BodyState();
}

class _BodyState extends State<DouConversationBody> {
  final _composer = GlobalKey();
  double _height = 0;
  bool _scheduled = false;

  void _measure() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final box = _composer.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize && box.size.height != _height) {
        setState(() => _height = box.size.height);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _measure();
    return Stack(
      children: [
        Positioned.fill(child: widget.timelineBuilder(_height)),
        Align(
          alignment: Alignment.bottomCenter,
          child: NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              _measure();
              return false;
            },
            child: SizeChangedLayoutNotifier(
              key: _composer,
              child: DouConversationSection(
                maxHeight: widget.maxComposerHeight,
                reverse: true,
                child: widget.composer,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
