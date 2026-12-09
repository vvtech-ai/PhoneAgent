/// 已包含模型倍率的服务端发布价格，不依赖模型名称或倍率推算。
class CallModelPrice {
  const CallModelPrice({
    required this.firstMinutePoints,
    required this.firstPeriodDurationMs,
    required this.blockDurationSeconds,
    required this.blockPoints,
  });
  final int firstMinutePoints, firstPeriodDurationMs;
  final int blockDurationSeconds, blockPoints;
  static const _max = 9007199254740991;
  bool get valid =>
      [
        firstMinutePoints,
        firstPeriodDurationMs,
        blockDurationSeconds,
        blockPoints,
      ].every((v) => v > 0 && v <= _max) &&
      blockDurationSeconds <= _max ~/ 1000;

  static CallModelPrice? fromApi(Map<String, dynamic> dto) =>
      _read({...dto, 'blockPoints': dto['sixSecondPoints']});
  static CallModelPrice? _read(Map value) {
    final fields = [
      value['firstMinutePoints'],
      value['firstPeriodDurationMs'],
      value['blockDurationSeconds'],
      value['blockPoints'],
    ];
    if (fields.any((v) => v is! int)) return null;
    final price = CallModelPrice(
      firstMinutePoints: fields[0] as int,
      firstPeriodDurationMs: fields[1] as int,
      blockDurationSeconds: fields[2] as int,
      blockPoints: fields[3] as int,
    );
    return price.valid ? price : null;
  }

  factory CallModelPrice.fromJson(Object? value) {
    final price = value is Map ? _read(value) : null;
    if (price == null) throw const FormatException('Invalid saved call price');
    return price;
  }
  Map<String, Object?> toJson() => {
    'firstMinutePoints': firstMinutePoints,
    'firstPeriodDurationMs': firstPeriodDurationMs,
    'blockDurationSeconds': blockDurationSeconds,
    'blockPoints': blockPoints,
  };
  int pointsForDuration(int durationMs) {
    final remaining = durationMs - firstPeriodDurationMs;
    if (remaining <= 0) return firstMinutePoints;
    final blockMs = blockDurationSeconds * 1000;
    return firstMinutePoints +
        ((remaining + blockMs - 1) ~/ blockMs) * blockPoints;
  }

  String get firstPeriodLabel => firstPeriodDurationMs == 60000
      ? '接通后首分钟'
      : '接通后首 ${firstPeriodDurationMs / 1000} 秒';
  String get blockLabel => '之后每 $blockDurationSeconds 秒';
}
