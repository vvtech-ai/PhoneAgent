import 'habit_recording.dart';

const habitFields = ['关系', '你怎么称呼对方', '对方怎么称呼你', '语气', '常说的话', '聊什么', '要注意的'];
const habitFieldKeys = [
  'relationship',
  'address_them',
  'address_me',
  'tone',
  'phrases',
  'topics',
  'notes',
];

class HabitToneTag {
  const HabitToneTag(this.name, this.description);

  factory HabitToneTag.fromMap(Map<String, dynamic> map) =>
      HabitToneTag(map['name'] as String, map['description'] as String);

  final String name, description;

  Map<String, String> toMap() => {'name': name, 'description': description};
}

const habitDefaultTones = [
  HabitToneTag('平和、放慢', '说明安排或回应对方时'),
  HabitToneTag('清楚、认真', '确认细节时'),
  HabitToneTag('轻快、开心', '聊到见面和安排时'),
];

class HabitLibrary {
  const HabitLibrary({
    this.recordings = const [],
    this.associations = const {},
    this.edits = const {},
    this.toneEdits = const {},
    this.serverContacts,
    this.watchConnected,
    this.watchConnection,
    this.watchSync,
  });

  final List<HabitRecording> recordings;
  final Map<String, HabitAssociation> associations;
  final Map<String, List<String>> edits;
  final Map<String, List<HabitToneTag>> toneEdits;
  final List<HabitContact>? serverContacts;
  final bool? watchConnected;
  final HabitWatchConnection? watchConnection;
  final HabitWatchSyncProgress? watchSync;

  HabitAssociation association(HabitClip clip) =>
      associations[clip.id] ?? const HabitAssociation();

  bool isPending(HabitRecording recording) => recording.clips.any(
    (clip) =>
        clip.canAssociate &&
        association(clip).status == HabitClipStatus.pending,
  );

  bool isLearned(HabitRecording recording) {
    if (recording.status?.label != null || isPending(recording)) return false;
    final linked = recording.clips.where(
      (clip) => association(clip).status == HabitClipStatus.linked,
    );
    return linked.isNotEmpty &&
        linked.every((clip) => clip.learningStatus == 'ready');
  }

  List<HabitContact> get learnedContacts {
    if (serverContacts case final contacts?) return contacts;
    final contacts = <String, HabitContact>{};
    for (final recording in recordings) {
      for (final clip in recording.clips) {
        final contact = association(clip).contact;
        if (contact != null) contacts.putIfAbsent(contact.phone, () => contact);
      }
    }
    return contacts.values.toList(growable: false);
  }

  Iterable<({HabitRecording recording, HabitClip clip})> clipsFor(
    String phone,
  ) sync* {
    for (final recording in recordings) {
      for (final clip in recording.clips) {
        if (association(clip).contact?.phone == phone) {
          yield (recording: recording, clip: clip);
        }
      }
    }
  }

  Iterable<HabitSpeaker> speakersFor(String phone) =>
      clipsFor(phone).map((part) => association(part.clip).speaker);

  HabitLibrary copyWith({
    List<HabitRecording>? recordings,
    Map<String, HabitAssociation>? associations,
    Map<String, List<String>>? edits,
    Map<String, List<HabitToneTag>>? toneEdits,
  }) => HabitLibrary(
    recordings: recordings ?? this.recordings,
    associations: associations ?? this.associations,
    edits: edits ?? this.edits,
    toneEdits: toneEdits ?? this.toneEdits,
    serverContacts: serverContacts,
    watchConnected: watchConnected,
    watchConnection: watchConnection,
    watchSync: watchSync,
  );
}

enum HabitWatchConnection {
  checking('正在检查手表连接'),
  unavailable('此设备暂不支持手表录音同步'),
  unpaired('未配对'),
  missingApp('已配对，未安装 PhoneAgent'),
  disconnected('暂未连接'),
  connected('已连接');

  const HabitWatchConnection(this.label);
  final String label;
}

enum HabitWatchSyncPhase {
  connecting,
  waiting,
  transferring,
  unavailable,
  unpaired,
  missingApp,
  empty,
  complete,
  failed,
}

class HabitWatchSyncProgress {
  const HabitWatchSyncProgress(
    this.phase,
    this.received,
    this.total, {
    this.id,
    this.updatedAt,
    this.emptyNoticeEligible = false,
    this.foregroundTransfer = false,
    this.responseTimedOut = false,
  });

  static HabitWatchSyncProgress? fromMap(Object? value) {
    if (value is! Map) return null;
    final phase = HabitWatchSyncPhase.values
        .where((phase) => phase.name == value['phase'])
        .firstOrNull;
    if (phase == null) return null;
    final received = value['received'] as int?;
    if (phase == HabitWatchSyncPhase.empty && received == null) return null;
    final updatedAtMs = value['updatedAtMs'] as int?;
    return HabitWatchSyncProgress(
      phase,
      received ?? 0,
      value['total'] as int?,
      id: value['id'] as String?,
      emptyNoticeEligible: value['emptyNoticeEligible'] == true,
      foregroundTransfer: value['foregroundTransfer'] == true,
      responseTimedOut: value['responseTimedOut'] == true,
      updatedAt: updatedAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
    );
  }

  final HabitWatchSyncPhase phase;
  final int received;
  final int? total;
  final String? id;
  final DateTime? updatedAt;
  final bool emptyNoticeEligible, foregroundTransfer, responseTimedOut;
}

enum HabitWatchSync { requested, empty, disconnected }

typedef HabitWatchSyncReceipt = ({HabitWatchSync status, String batchId});

enum HabitProfileSave { saved, duplicateNumber, unavailable }

abstract interface class HabitRepository {
  Future<HabitLibrary> load();
  Future<void> save(HabitLibrary library);
  Future<HabitWatchSyncReceipt> requestWatchSync();
  Stream<void> get watchArrivals;
}

abstract interface class HabitLearning {
  List<String> traits(Iterable<HabitSpeaker> speakers);
  String transcript(HabitClip clip, HabitSpeaker speaker);
  List<HabitSpeechLine> dialogue(HabitClip clip);
}
