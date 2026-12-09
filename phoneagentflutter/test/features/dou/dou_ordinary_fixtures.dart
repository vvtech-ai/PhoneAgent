import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/app_logs/domain/app_log_report.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/settings/domain/task_voice.dart';
import 'package:phone_agent/features/tasks/domain/task_records.dart';
import 'package:phone_agent/features/memory/presentation/pages/memory_editor_page.dart';

/// Give the production editor its real push/save/pop lifecycle in UI fixtures.
Widget douOrdinaryPageEntry(Widget page) => page is MemoryEditorPage
    ? Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push<void>(MaterialPageRoute(builder: (_) => page)),
            child: const Text('open-memory-editor'),
          ),
        ),
      )
    : page;

Future<void> openDouOrdinaryPage(WidgetTester tester, Widget page) async {
  await tester.pumpAndSettle();
  if (page is MemoryEditorPage) {
    await tester.tap(find.text('open-memory-editor'));
    await tester.pumpAndSettle();
  }
}

const douModels = CallModelCatalog('QWEN_OMNI_PLUS', [
  CallModel(
    id: 'QWEN_OMNI_PLUS',
    name: '合成模型',
    description: '保留当前模型说明',
    available: true,
    active: true,
    multiplier: 1,
  ),
]);
const douRecord = TaskRecord(
  id: 'synthetic',
  kind: TaskRecordKind.legacyTask,
  title: '合成任务',
  status: TaskStatus.executionError,
  rawStatus: 'ERROR',
);

class DouVoiceStore implements TaskVoiceStore {
  @override
  Future<TaskVoice> read() async => TaskVoice.maia;
  @override
  Future<void> write(TaskVoice voice) async {}
}

class DouLogs implements AppLogRepository {
  DouLogs(this.onUpload);
  final VoidCallback onUpload;
  @override
  Future<AppLogBundle> prepare() async => AppLogBundle(
    watermark: 1,
    count: 1,
    bytes: Uint8List.fromList([1]),
    fileName: 'synthetic.zip',
  );
  @override
  Future<void> upload(AppLogBundle bundle) async => onUpload();
  @override
  Future<void> acknowledge(AppLogBundle bundle) async {}
}

Widget douOrdinarySurface(Widget child) => Scaffold(
  body: NativePageBackground(child: SafeArea(child: child)),
);
