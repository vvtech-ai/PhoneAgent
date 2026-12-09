import '../../contacts/domain/contact_phone_policy.dart';

bool isWatchHabitRecording(Map<Object?, Object?> row) =>
    row['segment'] != null || row['source'] == 'Apple Watch';

bool canPlayServerHabitOriginal(Map<Object?, Object?>? row, String phone) =>
    row != null &&
    row['phone'] == phone &&
    !isWatchHabitRecording(row) &&
    row['original_removed'] != true;

enum HabitRecordingStatus {
  pending,
  needsCertification,
  uploading,
  processing,
  ready,
  failed;

  String? get label => switch (this) {
    pending => '等待上传',
    needsCertification => '等待本人声音认证',
    uploading => '上传中',
    processing => '正在筛选片段',
    failed => '处理失败',
    ready => null,
  };
}

class HabitRecording {
  const HabitRecording({
    required this.id,
    required this.name,
    required this.path,
    required this.startedAt,
    required this.durationMs,
    required this.source,
    this.status,
    this.displayClips,
    this.screeningMessage,
    this.originalBytes = 0,
  });

  factory HabitRecording.fromMap(Map<Object?, Object?> map) => HabitRecording(
    id: map['id'] as String,
    name: map['name'] as String,
    path: map['path'] as String,
    startedAt: DateTime.fromMillisecondsSinceEpoch(
      (map['startedAtMs'] as num).toInt(),
      isUtc: true,
    ),
    durationMs: (map['durationMs'] as num).toInt(),
    source: map['source'] as String,
    originalBytes: map['originalBytes'] as int? ?? 0,
  );

  final String id, name, path, source;
  final DateTime startedAt;
  final int durationMs;
  final int originalBytes;
  final HabitRecordingStatus? status;
  final List<HabitClip>? displayClips;
  final String? screeningMessage;
  bool get hasOriginal => status == null || path.isNotEmpty;
  bool get hasNoRecommendations =>
      status == HabitRecordingStatus.ready &&
      clips.every((clip) => clip.serverId == null);

  HabitRecording withScreening(
    HabitRecordingStatus status,
    List<HabitClip> visible, {
    String? originalPath,
    String? message,
  }) => HabitRecording(
    id: id,
    name: name,
    path: originalPath ?? path,
    startedAt: startedAt,
    durationMs: durationMs,
    source: source,
    status: status,
    displayClips: visible,
    screeningMessage: message,
    originalBytes: originalBytes,
  );

  Map<String, Object> toMap() => {
    'id': id,
    'name': name,
    'path': path,
    'startedAtMs': startedAt.millisecondsSinceEpoch,
    'durationMs': durationMs,
    'source': source,
  };

  List<HabitClip> get clips =>
      displayClips ??
      [
        for (int start = 0; start < durationMs; start += 10000)
          HabitClip(
            '$id:$start',
            start,
            start + 10000 < durationMs ? start + 10000 : durationMs,
          ),
      ];
}

class HabitClip {
  const HabitClip(
    this.id,
    this.startMs,
    this.endMs, {
    this.canAssociate = true,
    this.kind = 'UNMATCHED',
    this.learningStatus,
    this.serverId,
    this.version,
    this.ownerTranscript = const [],
  });

  final String id;
  final int startMs, endMs;
  final bool canAssociate;
  final String kind;
  final String? learningStatus;
  final List<String> ownerTranscript;
  final int? serverId, version;
  String get kindLabel => switch (kind) {
    'CALL' => '通话录音',
    'WINDOW' => '通话时段 · 仅供试听',
    _ => '未找到对应通话',
  };
}

enum HabitSpeaker {
  a('A'),
  b('B');

  const HabitSpeaker(this.label);

  final String label;
}

class HabitOwnerLine {
  const HabitOwnerLine(
    this.text, {
    this.startMs,
    this.endMs,
    this.tone,
    this.toneLabel,
  });

  final String text;
  final int? startMs, endMs;
  final double? tone;
  final String? toneLabel;

  static List<HabitOwnerLine> read(Object? lines, int durationMs) {
    if (lines is! List) return const [];
    return [
      for (final row in lines.whereType<Map>())
        if ((row['who'] ?? row['speaker']) == 'me')
          if (row['text'] case final String text when text.trim().isNotEmpty)
            _line(text, row, durationMs),
    ];
  }

  static HabitOwnerLine _line(String text, Map row, int durationMs) {
    final start = row['start_s'];
    final end = row['end_s'];
    final tone = row['tone'];
    final level = tone is Map ? tone['level'] : null;
    final label = tone is Map && tone['label'] is String
        ? (tone['label'] as String).trim()
        : null;
    final double? energy =
        level is num && level.isFinite && level >= 0 && level <= 1
        ? level.toDouble()
        : null;
    if (start is! num ||
        end is! num ||
        !start.isFinite ||
        !end.isFinite ||
        start < 0 ||
        end <= start ||
        end * 1000 > durationMs + 0.5) {
      return HabitOwnerLine(text);
    }
    final begin = (start * 1000).round();
    final finish = (end * 1000).round();
    return begin < finish
        ? HabitOwnerLine(
            text,
            startMs: begin,
            endMs: finish,
            tone: energy,
            toneLabel: label == null || label.isEmpty ? null : label,
          )
        : HabitOwnerLine(text);
  }

  Map<String, Object> toMap() => {
    'who': 'me',
    'text': text,
    if (startMs != null) 'start_s': startMs! / 1000,
    if (endMs != null) 'end_s': endMs! / 1000,
    if (tone != null || toneLabel != null)
      'tone': {'level': ?tone, 'label': ?toneLabel},
  };
}

class HabitSpeechLine {
  const HabitSpeechLine(this.speaker, this.text, this.range, this.energy);

  final HabitSpeaker speaker;
  final String text;
  final HabitClip range;
  final double energy;
}

class HabitContact {
  const HabitContact(
    this.name,
    this.phone, {
    this.summary,
    this.recordingCount,
  });

  final String name, phone;
  final String? summary;
  final int? recordingCount;

  static HabitContact? parse(String name, String phone) {
    final resolved = ContactPhonePolicy.resolve(phone);
    if (name.trim().isEmpty || resolved == null || resolved.country != 'CN') {
      return null;
    }
    var normalized = resolved.lookup;
    if (!normalized.startsWith('0') &&
        !RegExp(r'^1[3-9]\d{9}$').hasMatch(normalized) &&
        (phone.trim().startsWith('+86') || phone.trim().startsWith('0086'))) {
      normalized = '0$normalized';
    }
    if (!RegExp(r'^(?:1[3-9]\d{9}|0[1-9]\d{8,10}|[2-9]\d{6,7})$')
        .hasMatch(normalized)) {
      return null;
    }
    return HabitContact(name.trim(), normalized);
  }
}

enum HabitClipStatus { pending, skipped, linked }

class HabitAssociation {
  const HabitAssociation({
    this.skipped = false,
    this.contact,
    this.speaker = HabitSpeaker.a,
  });

  factory HabitAssociation.fromMap(Map<String, dynamic> map) =>
      HabitAssociation(
        skipped: map['skipped'] == true,
        contact: HabitContact.parse(
          map['name'] as String? ?? '',
          map['phone'] as String? ?? '',
        ),
        speaker: map['speaker'] == 'b' ? HabitSpeaker.b : HabitSpeaker.a,
      );

  final bool skipped;
  final HabitContact? contact;
  final HabitSpeaker speaker;

  HabitClipStatus get status => contact != null
      ? HabitClipStatus.linked
      : skipped
      ? HabitClipStatus.skipped
      : HabitClipStatus.pending;

  Map<String, Object?> toMap() => {
    'skipped': skipped,
    'name': contact?.name,
    'phone': contact?.phone,
    if (contact != null) 'speaker': speaker.name,
  };
}
