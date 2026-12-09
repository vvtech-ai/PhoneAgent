import 'dart:typed_data';

class DramaParameter {
  const DramaParameter(
    this.key,
    this.label,
    this.description,
    this.min,
    this.max,
    this.step,
    this.precision,
    this.unit,
    this.left,
    this.right,
  );
  final String key, label, description, unit, left, right;
  final double min, max, step;
  final int precision;
  static const sliders = [
    DramaParameter(
      'speed',
      '语速',
      '说话快慢。1 是正常速度，0.5 慢一半，2 快一倍。',
      .5,
      2,
      .05,
      2,
      '×',
      '慢',
      '快',
    ),
    DramaParameter(
      'volume',
      '音量',
      '整体大小声，单位分贝。0 不变，正数更响，负数更轻。',
      -12,
      12,
      .5,
      1,
      ' dB',
      '低',
      '高',
    ),
    DramaParameter(
      'temperature',
      '表现力',
      '越高语气越多变、更有戏；越低越平稳、每次都差不多。',
      0,
      1,
      .05,
      2,
      '',
      '稳定',
      '多变',
    ),
    DramaParameter(
      'top_p',
      '多样性',
      '控制发音选择的范围。调低更保守，调高更自由。',
      0,
      1,
      .05,
      2,
      '',
      '保守',
      '自由',
    ),
    DramaParameter(
      'repetition_penalty',
      '防重复',
      '减少卡顿、重复同一个音的情况。大于 1 越大越不容易重复。',
      1,
      2,
      .05,
      2,
      '',
      '弱',
      '强',
    ),
    DramaParameter(
      'chunk_length',
      '分段长度',
      '长文本每段切多少字处理。大一点更连贯，小一点出声更快。',
      100,
      300,
      10,
      0,
      ' 字',
      '100',
      '300',
    ),
  ];
}

class DramaDraft {
  DramaDraft(Map<String, Object> parameters)
    : parameters = Map.unmodifiable(parameters) {
    if (!valid) throw const FormatException('Invalid Drama parameters');
  }
  final Map<String, Object> parameters;
  bool get valid {
    if (parameters.length != keys.length ||
        !parameters.keys.every(keys.contains)) {
      return false;
    }
    for (final p in DramaParameter.sliders) {
      final v = parameters[p.key];
      if (v is! num ||
          !v.isFinite ||
          v < p.min ||
          v > p.max ||
          (p.key == 'chunk_length' && v != v.roundToDouble())) {
        return false;
      }
    }
    return {'normal', 'balanced', 'low'}.contains(parameters['latency']);
  }

  DramaDraft change(String key, Object value) =>
      DramaDraft({...parameters, key: value});
  bool same(DramaDraft other) =>
      parameters.length == other.parameters.length &&
      parameters.entries.every((e) => other.parameters[e.key] == e.value);
  static const keys = {
    'speed',
    'volume',
    'temperature',
    'top_p',
    'repetition_penalty',
    'chunk_length',
    'latency',
  };
}

class DramaVoiceConfiguration {
  const DramaVoiceConfiguration({
    required this.modelId,
    required this.editable,
    required this.rowVersion,
    required this.value,
    required this.defaults,
  });

  final String modelId;
  final bool editable;
  final int? rowVersion;
  final DramaDraft value, defaults;
}

abstract interface class DramaVoiceSettingsRepository {
  Future<DramaVoiceConfiguration> load(String modelId);
  Future<DramaVoiceConfiguration> save(
    DramaVoiceConfiguration configuration,
    DramaDraft draft,
  );
  Future<Uint8List> preview(
    DramaVoiceConfiguration configuration,
    DramaDraft draft,
    String text,
  );
  void cancelPreview();
}
