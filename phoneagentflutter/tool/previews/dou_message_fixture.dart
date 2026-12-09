import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:phone_agent/features/conversation/domain/artifacts/task_artifact.dart';
import 'package:phone_agent/features/conversation/domain/artifacts/task_artifact_download.dart';
import 'package:phone_agent/features/conversation/domain/conversation_messages.dart';
import 'package:phone_agent/features/conversation/presentation/controller/task_artifact_download_controller.dart';
import 'package:phone_agent/features/translation_history/presentation/controller/recording_audio_controller.dart';

/// Explicit synthetic ports only. The production download controller owns its
/// normal busy/saved/failure projection; no filesystem, SDK or service is used.
class DouMessagePreviewFixture extends ChangeNotifier {
  DouMessagePreviewFixture() {
    _files = _MemoryFiles(notifyListeners);
    downloads = TaskArtifactDownloadController(
      repository: _files,
      destination: _files,
      isCurrent: () => !_disposed,
    );
  }
  late final _MemoryFiles _files;
  late final TaskArtifactDownloadController downloads;
  bool _disposed = false, playing = false;
  int? selected;
  int plays = 0, recordingSaves = 0;
  static const artifact = TaskArtifact(
    id: 'batch-receipt-csv.cw.Yg',
    kind: TaskArtifactKind.batchCsv,
    fileName: '合成回执.csv',
    mimeType: 'text/csv',
    status: 'READY',
    itemCount: 3,
  );
  static const options = ConversationMessage(
    id: 'synthetic-options',
    role: MessageRole.assistant,
    text: '合成选项：可从按钮起手横滑，再独立点击。',
    options: [
      ConversationOption('合成选项甲', '仅更新此隔离场景'),
      ConversationOption('合成选项乙', '不会执行电话或服务请求'),
    ],
  );
  List<ConversationMessage> get messages => [
    const ConversationMessage(
      id: 'synthetic-text',
      role: MessageRole.assistant,
      text: '合成可复制文本：支持完整消息换边，长按仍用原复制菜单。',
    ),
    options.copyWith(
      optionsLocked: selected != null,
      selectedOptionIndex: selected,
    ),
    const ConversationMessage(
      id: 'synthetic-artifact',
      role: MessageRole.assistant,
      text: '',
      artifact: artifact,
    ),
    if (selected case final index?)
      ConversationMessage(
        id: 'synthetic-answer',
        role: MessageRole.user,
        text: options.options[index].label,
      ),
  ];
  bool choose(String id, int index) {
    if (id != options.id || selected != null) return false;
    selected = index;
    notifyListeners();
    return true;
  }

  RecordingAudioState get recording => RecordingAudioState(
    phase: playing ? RecordingAudioPhase.playing : RecordingAudioPhase.paused,
    durationMillis: 30000,
    positionMillis: 1000,
    waveform: const [.1, .4, .7, .3],
  );
  void play() {
    plays++;
    playing = !playing;
    notifyListeners();
  }

  void saveRecording() {
    recordingSaves++;
    notifyListeners();
  }

  String get status =>
      '合成端口 · 下载${_files.requests} 查看${_files.opens} '
      '播放$plays 录音保存$recordingSaves（无音频/文件）';
  @override
  void dispose() {
    _disposed = true;
    // The overridden ChangeNotifierProvider owns the notifier disposal.
    super.dispose();
  }
}

class _MemoryFiles implements TaskArtifactRepository, TaskFileDestination {
  _MemoryFiles(this.changed);
  final VoidCallback changed;
  int requests = 0, opens = 0;
  @override
  Future<Uint8List> download(TaskArtifact artifact) async {
    requests++;
    changed();
    await Future<void>.delayed(const Duration(seconds: 2));
    return Uint8List.fromList(utf8.encode('name,status\nsynthetic,preview'));
  }

  @override
  Future<TaskFileSaved?> save(
    String id,
    TaskArtifact artifact,
    Uint8List bytes,
  ) async => const TaskFileSaved('memory:synthetic-preview-only');
  @override
  Future<void> open(TaskFileSaved saved) async {
    opens++;
    changed();
  }

  @override
  Future<void> cancel(String id) async {}
}
