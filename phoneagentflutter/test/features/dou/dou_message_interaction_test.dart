import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/task_artifact_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/dou/dou_message_dock.dart';
import 'package:phone_agent/core/design/dou/dou_message_dock_scope.dart';
import 'package:phone_agent/features/conversation/domain/conversation_messages.dart';
import 'package:phone_agent/features/conversation/domain/artifacts/task_artifact.dart';
import 'package:phone_agent/features/conversation/domain/artifacts/task_artifact_download.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/conversation/presentation/controller/task_artifact_download_controller.dart';
import 'package:phone_agent/features/conversation/presentation/controller/voice_input_state.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/conversation_composer.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/voice_composer_binding.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/receipts/call_recording_control.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/task_artifact_card.dart';
import 'package:phone_agent/features/translation_history/presentation/controller/recording_audio_controller.dart';

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(platform: TargetPlatform.iOS),
  home: DouLayoutScope(
    data: const DouLayoutData(enabled: true),
    child: Scaffold(body: child),
  ),
);
void _wide(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(960, 675);
  addTearDown(tester.view.reset);
}

class _Files implements TaskArtifactRepository, TaskFileDestination {
  final request = Completer<Uint8List>();
  int downloads = 0, opens = 0, saves = 0;
  @override
  Future<Uint8List> download(TaskArtifact artifact) {
    downloads++;
    return request.future;
  }

  @override
  Future<TaskFileSaved?> save(
    String id,
    TaskArtifact artifact,
    Uint8List bytes,
  ) async {
    saves++;
    return const TaskFileSaved('fixture.csv');
  }

  @override
  Future<void> open(TaskFileSaved saved) async {
    opens++;
  }

  @override
  Future<void> cancel(String id) async {}
}

void main() {
  testWidgets(
    'two pending rounds keep selected old group inactive after moving',
    (tester) async {
      _wide(tester);
      const first = ConversationMessage(
        id: 'a',
        role: MessageRole.assistant,
        text: '请选择',
        options: [ConversationOption('选项甲', ''), ConversationOption('选项乙', '')],
      );
      const next = ConversationMessage(
        id: 'b',
        role: MessageRole.assistant,
        text: '请选择',
        options: [ConversationOption('选项甲', ''), ConversationOption('选项乙', '')],
      );
      var messages = <ConversationMessage>[first];
      var active = 'a', chooses = 0;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, update) => ConversationPage(
              state: ConversationState(
                entry: const ConversationEntry(
                  sessionId: 'session',
                  ownerEpoch: 1,
                ),
                voiceMode: false,
                messages: messages,
                activeOptionsId: active,
              ),
              modelName: '当前模型',
              onClose: () {},
              onToggle: () {},
              onSend: (_) => false,
              onChoose: (id, index) {
                chooses++;
                update(() {
                  messages = [
                    first.copyWith(
                      optionsLocked: true,
                      selectedOptionIndex: index,
                    ),
                    const ConversationMessage(
                      id: 'answer',
                      role: MessageRole.user,
                      text: '选项甲',
                    ),
                    next,
                  ];
                  active = 'b';
                });
                return true;
              },
              onRetry: () {},
              onNotice: (_) {},
              onModels: () {},
            ),
          ),
        ),
      );
      final old = find.byKey(const ValueKey('option:a:0'));
      await tester.drag(old, const Offset(150, 3));
      await tester.pumpAndSettle();
      expect(chooses, 0);
      expect(tester.getRect(old).left, greaterThan(450));
      await tester.tap(old);
      await tester.pumpAndSettle();
      expect(chooses, 1);
      await tester.ensureVisible(old);
      await tester.pumpAndSettle();
      expect(tester.widget<InkWell>(old).onTap, isNull);
      expect(
        find.byWidgetPredicate(
          (w) => w is Material && w.color == const Color(0xFFEAF3FF),
        ),
        findsOneWidget,
      );
      await tester.drag(old, const Offset(-150, 2));
      await tester.pumpAndSettle();
      await tester.tap(old);
      expect(chooses, 1);
      final current = find.byKey(const ValueKey('option:b:0'));
      await tester.ensureVisible(current);
      await tester.pumpAndSettle();
      expect(tester.getRect(current).left, lessThan(350));
      expect(tester.widget<InkWell>(current).onTap, isNotNull);
      expect(find.text('选项甲'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'recording group movement preserves waveform state and original media actions',
    (tester) async {
      _wide(tester);
      final positions = DouMessageDockController();
      addTearDown(positions.dispose);
      var plays = 0, saves = 0;
      await tester.pumpWidget(
        _app(
          DouMessageDockScope(
            controller: positions,
            child: Align(
              alignment: Alignment.topLeft,
              child: DouMessageDock(
                identity: ('call', 'attempt'),
                preferredWidth: 280,
                child: CallRecordingControl(
                  compact: false,
                  state: const RecordingAudioState(
                    phase: RecordingAudioPhase.playing,
                    positionMillis: 1000,
                    durationMillis: 30000,
                    waveform: [.2, .4],
                  ),
                  onPrimary: () => plays++,
                  onSave: () => saves++,
                ),
              ),
            ),
          ),
        ),
      );
      final owner = tester.state(find.byType(CallRecordingControl));
      final primary = find.byKey(const ValueKey('recording-primary'));
      await tester.drag(primary, const Offset(160, 2));
      await tester.pump(const Duration(milliseconds: 250));
      expect(plays, 0);
      expect(saves, 0);
      expect(tester.state(find.byType(CallRecordingControl)), same(owner));
      positions.move(('call', 'attempt'), DouMessageSide.left);
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.state(find.byType(CallRecordingControl)), same(owner));
      await tester.tap(primary);
      expect(plays, 1);
      expect(saves, 0);
      expect(find.text('通话录音'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'real artifact download busy and saved state survive group moves',
    (tester) async {
      _wide(tester);
      final files = _Files();
      final controller = TaskArtifactDownloadController(
        repository: files,
        destination: files,
        isCurrent: () => true,
      );
      final positions = DouMessageDockController();
      addTearDown(positions.dispose);
      final owner = Object();
      const artifact = TaskArtifact(
        id: 'batch-receipt-csv.cw.Yg',
        kind: TaskArtifactKind.batchCsv,
        fileName: '原回执.csv',
        mimeType: 'text/csv',
        status: 'READY',
        itemCount: 3,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskArtifactDownloadProvider.overrideWith(
              (ref, owner) => controller,
            ),
          ],
          child: _app(
            DouMessageDockScope(
              controller: positions,
              child: DouMessageDock(
                identity: 'artifact',
                preferredWidth: 280,
                child: TaskArtifactCard(artifact: artifact, owner: owner),
              ),
            ),
          ),
        ),
      );
      final download = find.text('下载回执');
      await tester.drag(download, const Offset(160, 2));
      await tester.pumpAndSettle();
      expect(files.downloads, 0);
      await tester.tap(download);
      await tester.pump();
      expect(files.downloads, 1);
      positions.move('artifact', DouMessageSide.left);
      await tester.pump(const Duration(milliseconds: 250));
      expect(files.downloads, 1);
      expect(
        controller.state(artifact.id).phase,
        ArtifactDownloadPhase.downloading,
      );
      files.request.complete(Uint8List.fromList([1, 2, 3]));
      await tester.pumpAndSettle();
      expect(files.saves, 1);
      expect(find.text('原回执.csv'), findsOneWidget);
      expect(find.text('3 条回执'), findsOneWidget);
      expect(find.text('查看'), findsOneWidget);
      positions.move('artifact', DouMessageSide.right);
      await tester.pumpAndSettle();
      expect(files.downloads, 1);
      await tester.tap(find.text('查看'));
      await tester.pumpAndSettle();
      expect(files.opens, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'voice model stays near right control and yields to original hint',
    (tester) async {
      _wide(tester);
      var hint = '';
      late StateSetter updateHint;
      await tester.pumpWidget(
        _app(
          Align(
            alignment: Alignment.bottomCenter,
            child: StatefulBuilder(
              builder: (context, update) {
                updateHint = update;
                return ConversationComposer(
                  voiceMode: true,
                  canSend: true,
                  modelName: '当前模型',
                  onToggle: () {},
                  onSend: (_) => false,
                  onNotice: (_) {},
                  onModels: () {},
                  voice: VoiceComposerBinding(
                    state: const VoiceInputState(),
                    guideHint: hint,
                    onPress: () {},
                    onRelease: () {},
                    onCancel: () {},
                  ),
                );
              },
            ),
          ),
        ),
      );
      final model = find.byKey(const ValueKey('conversation-model'));
      final voice = find.byKey(const ValueKey('conversation-voice-button'));
      final modelWithoutHint = tester.getRect(model);
      expect(
        (modelWithoutHint.right - tester.getRect(voice).right).abs(),
        lessThan(2),
      );
      final voiceBefore = tester.getRect(voice);
      updateHint(() => hint = '按住说话，松开发送');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getRect(voice), voiceBefore);
      final modelWithHint = tester.getRect(model);
      expect(modelWithHint.top, lessThan(modelWithoutHint.top));
      final bubble = tester.getRect(find.text('按住说话，松开发送'));
      expect(modelWithHint.bottom, lessThanOrEqualTo(bubble.top));
      expect(bubble.right, lessThanOrEqualTo(960));
      expect(tester.takeException(), isNull);
    },
  );
}
