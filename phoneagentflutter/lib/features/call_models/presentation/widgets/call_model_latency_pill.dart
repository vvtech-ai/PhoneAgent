import 'package:flutter/material.dart';

import '../../domain/call_model_quality.dart';

/// Node response quality only; never a call readiness or billing signal.
class CallModelLatencyPill extends StatelessWidget {
  const CallModelLatencyPill({
    super.key,
    required this.sample,
    this.loading = false,
    this.rowIndex = 0,
  });

  final CallModelReading? sample;
  final bool loading;
  final int rowIndex;
  static const loadingLabel = '正在加载模型状态';

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Semantics(
        label: loadingLabel,
        child: _LoadingLatencyPill(rowIndex: rowIndex),
      );
    }
    final reading = sample;
    final unavailable = reading?.confirmedUnavailable == true;
    final unknown =
        reading == null || reading.latencyMs == null && !unavailable;
    final measured = unknown ? null : reading.quality;
    final quality = switch (measured) {
      CallModelQuality.good => '良好',
      CallModelQuality.fair => '一般',
      CallModelQuality.high => '较高',
      CallModelQuality.unavailable || null => '',
    };
    final color = switch (measured) {
      CallModelQuality.good => const Color(0xFF34C759),
      CallModelQuality.fair => const Color(0xFFFFCC00),
      CallModelQuality.high => const Color(0xFFFF9500),
      CallModelQuality.unavailable => const Color(0xFFFF3B30),
      null => const Color(0xFFD1D5DB),
    };
    final label = unknown
        ? '模型延迟暂无数据'
        : unavailable
        ? '模型不可用'
        : '模型延迟$quality，${reading.latencyMs}毫秒';
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Container(
          constraints: BoxConstraints(
            minHeight: 16,
            minWidth: unavailable ? 44 : 38,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(
            unknown
                ? ''
                : unavailable
                ? '不可用'
                : '${reading.latencyMs}ms',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9,
              height: 1.2,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingLatencyPill extends StatefulWidget {
  const _LoadingLatencyPill({required this.rowIndex});

  final int rowIndex;

  @override
  State<_LoadingLatencyPill> createState() => _LoadingLatencyPillState();
}

class _LoadingLatencyPillState extends State<_LoadingLatencyPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cycle = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );
  bool? _reduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == reduceMotion) return;
    _reduceMotion = reduceMotion;
    _cycle.repeat(period: Duration(milliseconds: reduceMotion ? 1600 : 1050));
  }

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  Widget _dot(int index) {
    final reduceMotion = _reduceMotion == true;
    final offset =
        (widget.rowIndex % 6 * 80 + index * 150) / (reduceMotion ? 1600 : 1050);
    final phase = (_cycle.value - offset) % 1.0;
    final peak = reduceMotion ? 0.5 : 0.4;
    final end = reduceMotion ? 1.0 : 0.8;
    final strength = Curves.easeInOut.transform(
      phase < peak
          ? phase / peak
          : ((end - phase) / (end - peak)).clamp(0.0, 1.0),
    );
    final restingOpacity = reduceMotion ? 0.35 : 0.28;
    return Transform.translate(
      offset: Offset(0, reduceMotion ? 0 : -2 * strength),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(
            0xFF6E737B,
          ).withValues(alpha: restingOpacity + (1 - restingOpacity) * strength),
          shape: BoxShape.circle,
        ),
        child: const SizedBox.square(dimension: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 18,
    decoration: BoxDecoration(
      color: const Color(0xFFD1D5DB),
      borderRadius: BorderRadius.circular(9),
    ),
    child: AnimatedBuilder(
      animation: _cycle,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 3,
        children: [for (var index = 0; index < 3; index++) _dot(index)],
      ),
    ),
  );
}
