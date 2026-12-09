import 'package:flutter/material.dart';

enum VoiceHintDirection { down, up, left, right }

/// Retains the last appearance until the whole bubble has faded out.
class NativeVoiceHintBubble extends StatefulWidget {
  const NativeVoiceHintBubble({
    super.key,
    required this.hint,
    required this.cancel,
    this.direction = VoiceHintDirection.down,
  });
  final String hint;
  final bool cancel;
  final VoiceHintDirection direction;

  @override
  State<NativeVoiceHintBubble> createState() => _BubbleState();
}

class _BubbleState extends State<NativeVoiceHintBubble> {
  late String _text = widget.hint;
  late bool _cancel = widget.cancel;
  late bool _visible = widget.hint.isNotEmpty;

  @override
  void didUpdateWidget(covariant NativeVoiceHintBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hint.isNotEmpty) {
      _text = widget.hint;
      _cancel = widget.cancel;
      _visible = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _cancel ? const Color(0xFFE5484D) : const Color(0xFF202733);
    final horizontal =
        widget.direction == VoiceHintDirection.left ||
        widget.direction == VoiceHintDirection.right;
    final label = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Text(
        _text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13,
          height: 16 / 13,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
    final pointsLeft = widget.direction == VoiceHintDirection.left;
    final arrowKey = ValueKey('voice-guide-${widget.direction.name}-arrow');
    final tip = CustomPaint(
      key: arrowKey,
      size: const Size(14, 7),
      painter: _TipPainter(color, widget.direction),
    );
    return AnimatedOpacity(
      opacity: widget.hint.isEmpty ? 0 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 140),
      onEnd: () {
        if (mounted && widget.hint.isEmpty && _visible) {
          setState(() => _visible = false);
        }
      },
      child: _visible
          ? (horizontal
                ? CustomPaint(
                    key: arrowKey,
                    painter: _SideBubblePainter(color, pointsLeft: pointsLeft),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: pointsLeft ? _SideBubblePainter.tipWidth : 0,
                        right: pointsLeft ? 0 : _SideBubblePainter.tipWidth,
                      ),
                      child: label,
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.direction == VoiceHintDirection.up) tip,
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1F000000),
                              blurRadius: 2,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                        child: label,
                      ),
                      if (widget.direction == VoiceHintDirection.down) tip,
                    ],
                  ))
          : const SizedBox.shrink(),
    );
  }
}

/// The tail starts inside the rounded end so its base has no exposed edge.
class _SideBubblePainter extends CustomPainter {
  const _SideBubblePainter(this.color, {required this.pointsLeft});
  static const tipWidth = 7.0;
  final Color color;
  final bool pointsLeft;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= tipWidth || size.height == 0) return;
    final body = Rect.fromLTWH(
      pointsLeft ? tipWidth : 0,
      0,
      size.width - tipWidth,
      size.height,
    );
    final base = pointsLeft ? body.left + 4 : body.right - 4;
    final tip = Path()
      ..moveTo(base, body.center.dy - 7)
      ..lineTo(pointsLeft ? 0 : size.width, body.center.dy)
      ..lineTo(base, body.center.dy + 7)
      ..close();
    final capsule = Path()
      ..addRRect(
        RRect.fromRectAndRadius(body, Radius.circular(body.height / 2)),
      );
    final outline = Path.combine(PathOperation.union, capsule, tip);
    canvas.drawShadow(outline, const Color(0x1F000000), 1, false);
    canvas.drawPath(outline, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SideBubblePainter oldDelegate) =>
      color != oldDelegate.color || pointsLeft != oldDelegate.pointsLeft;
}

class _TipPainter extends CustomPainter {
  const _TipPainter(this.color, this.direction);
  final Color color;
  final VoiceHintDirection direction;
  @override
  void paint(Canvas canvas, Size size) {
    final vertices = switch (direction) {
      VoiceHintDirection.down => [
        Offset.zero,
        Offset(size.width, 0),
        Offset(size.width / 2, size.height),
      ],
      VoiceHintDirection.up => [
        Offset(0, size.height),
        Offset(size.width, size.height),
        Offset(size.width / 2, 0),
      ],
      VoiceHintDirection.right => [
        Offset.zero,
        Offset(0, size.height),
        Offset(size.width, size.height / 2),
      ],
      VoiceHintDirection.left => [
        Offset(size.width, 0),
        Offset(size.width, size.height),
        Offset(0, size.height / 2),
      ],
    };
    final tip = Path()
      ..moveTo(vertices[0].dx, vertices[0].dy)
      ..lineTo(vertices[1].dx, vertices[1].dy)
      ..lineTo(vertices[2].dx, vertices[2].dy)
      ..close();
    canvas.drawPath(tip, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TipPainter oldDelegate) =>
      color != oldDelegate.color || direction != oldDelegate.direction;
}
