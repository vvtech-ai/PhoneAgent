import 'package:flutter/material.dart';

import '../../domain/drama_voice_settings.dart';

class DramaVoiceParameter extends StatelessWidget {
  const DramaVoiceParameter({
    super.key,
    required this.parameter,
    required this.value,
    this.showDescription = true,
    this.onChanged,
  });

  final DramaParameter parameter;
  final double value;
  final bool showDescription;
  final ValueChanged<double>? onChanged;

  String _format(double value) => switch (parameter.key) {
    'speed' =>
      '${value == value.truncateToDouble() ? value.toStringAsFixed(1) : double.parse(value.toStringAsFixed(2))}×',
    'volume' => '${value > 0 ? '+' : ''}${value.toStringAsFixed(1)} dB',
    _ => '${value.toStringAsFixed(parameter.precision)}${parameter.unit}',
  };

  @override
  Widget build(BuildContext context) {
    final p = parameter;
    const secondary = TextStyle(
      color: Color(0xFF667085),
      fontSize: 13,
      height: 1.7,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                p.label,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFEDF5FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _format(value),
                style: const TextStyle(
                  color: Color(0xFF0A84FF),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        if (showDescription) ...[
          const SizedBox(height: 6),
          Text(p.description, style: secondary),
        ],
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: const Color(0xFF0A84FF),
            inactiveTrackColor: const Color(0xFFD5D8DE),
            disabledActiveTrackColor: const Color(0xFFB9BFC9),
            disabledInactiveTrackColor: const Color(0xFFD5D8DE),
            thumbColor: const Color(0xFF0A84FF),
            disabledThumbColor: const Color(0xFFB9BFC9),
            trackShape: const RoundedRectSliderTrackShape(),
            thumbShape: const RoundSliderThumbShape(
              elevation: 0,
              pressedElevation: 0,
            ),
            tickMarkShape: SliderTickMarkShape.noTickMark,
            showValueIndicator: ShowValueIndicator.never,
          ),
          child: Slider(
            key: ValueKey('drama-param:${p.key}'),
            value: value,
            min: p.min,
            max: p.max,
            divisions: ((p.max - p.min) / p.step).round(),
            semanticFormatterCallback: (v) => '${p.label} ${_format(v)}',
            onChanged: onChanged,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(p.left, style: secondary)),
            Flexible(
              child: Text(p.right, style: secondary, textAlign: TextAlign.end),
            ),
          ],
        ),
      ],
    );
  }
}

class DramaVoiceLatencyControl extends StatelessWidget {
  const DramaVoiceLatencyControl({
    super.key,
    required this.value,
    this.onChanged,
  });

  final String value;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFFF1F2F4),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final labels = const {
            'normal': '保质量',
            'balanced': '平衡',
            'low': '低延迟',
          };
          final fits =
              MediaQuery.textScalerOf(context).scale(14) * 10 + 40 <=
              constraints.maxWidth;
          final buttons = [
            for (final option in labels.entries)
              _segment(option.key, option.value),
          ];
          return fits
              ? Row(
                  children: [
                    for (final button in buttons) Expanded(child: button),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: buttons,
                );
        },
      ),
    ),
  );
  Widget _segment(String key, String label) {
    final selected = value == key;
    final change = onChanged;
    final color = selected ? const Color(0xFF111827) : const Color(0xFF667085);
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: Opacity(
        opacity: change == null ? .48 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x14000000),
                      offset: Offset(0, 1),
                      blurRadius: 2,
                    ),
                  ]
                : const [],
          ),
          child: TextButton(
            onPressed: change == null ? null : () => change(key),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              foregroundColor: color,
              disabledForegroundColor: color,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
