import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Presentation only. Sending and acknowledgement stay in the session owner.
class TranslationDtmfPad extends StatelessWidget {
  const TranslationDtmfPad({
    super.key,
    required this.enabled,
    required this.onDigit,
    this.enhanced = false,
    this.expanded = false,
  });
  final bool enabled, enhanced, expanded;
  final ValueChanged<String> onDigit;

  @override
  Widget build(BuildContext context) {
    final scale = expanded ? 1 / .72 : 1.0;
    final fontSize = 21 * scale;
    final rowHeight = math.max(
      42.0 * scale,
      MediaQuery.textScalerOf(context).scale(fontSize) * 1.3,
    );
    return FractionallySizedBox(
      widthFactor: expanded ? 1 : .72,
      child: Material(
        color: const Color(0x66192B50),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final row in ['123', '456', '789', '*0#']) ...[
              if (row != '123') const SizedBox(height: 1),
              SizedBox(
                height: rowHeight,
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final digit in row.split(''))
                        _DtmfKey(
                          key: ValueKey('translation-key-state-$digit'),
                          digit: digit,
                          enabled: enabled,
                          enhanced: enhanced,
                          width: expanded
                              ? constraints.maxWidth / 3
                              : math.min(64, constraints.maxWidth / 3),
                          height: rowHeight,
                          fontSize: fontSize,
                          onInput: onDigit,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DtmfKey extends StatefulWidget {
  const _DtmfKey({
    super.key,
    required this.digit,
    required this.enabled,
    required this.enhanced,
    required this.width,
    required this.height,
    required this.fontSize,
    required this.onInput,
  });
  final String digit;
  final bool enabled, enhanced;
  final double width, height, fontSize;
  final ValueChanged<String> onInput;
  @override
  State<_DtmfKey> createState() => _KeyState();
}

class _KeyState extends State<_DtmfKey> {
  bool _pressed = false;
  void _press(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  void didUpdateWidget(_DtmfKey oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || !widget.enhanced) _pressed = false;
  }

  void _input() {
    _press(false);
    if (widget.enabled) widget.onInput(widget.digit);
  }

  @override
  Widget build(BuildContext context) {
    final pressed = widget.enabled && widget.enhanced && _pressed;
    final visual = Container(
      decoration: BoxDecoration(
        color: pressed ? const Color(0xFF2979FF) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Text(
        widget.digit,
        style: TextStyle(color: Colors.white, fontSize: widget.fontSize),
      ),
    );
    return Semantics(
      key: ValueKey('translation-dtmf-${widget.digit}'),
      container: true,
      button: true,
      enabled: widget.enabled,
      label: widget.digit,
      onTap: widget.enabled ? _input : null,
      child: ExcludeSemantics(
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Listener(
            onPointerDown: widget.enabled && widget.enhanced
                ? (_) => _press(true)
                : null,
            onPointerUp: (_) => _press(false),
            onPointerCancel: (_) => _press(false),
            child: InkWell(
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.transparent,
              onTap: widget.enabled ? _input : null,
              child: MediaQuery.disableAnimationsOf(context) || !widget.enhanced
                  ? Transform.scale(scale: pressed ? .88 : 1, child: visual)
                  : AnimatedScale(
                      scale: pressed ? .88 : 1,
                      duration: const Duration(milliseconds: 90),
                      curve: Curves.fastOutSlowIn,
                      child: visual,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
