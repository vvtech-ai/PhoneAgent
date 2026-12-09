import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phone_agent/app/dou_layout_host.dart';
import 'package:phone_agent/app/task_artifact_providers.dart';
import 'package:phone_agent/core/platform/dou_layout_port.dart';
import 'package:phone_agent/features/calls/presentation/widgets/dou_special_safe_area.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/conversation_timeline_attachment.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_conversation_background.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/receipts/call_recording_control.dart';
import 'previews/dou_message_fixture.dart';

Future<void> main() async {
  if (!kDebugMode) throw UnsupportedError('DOU message preview is debug-only');
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.ensureSemantics();
  final initial = await initializeDouOrientation();
  runApp(DouMessagePreviewApp(initialSnapshot: initial));
}

/// Uses real device qualification/geometry. There is no force-DOU switch.
class DouMessagePreviewApp extends StatefulWidget {
  const DouMessagePreviewApp({super.key, this.initialSnapshot});
  final DouPlatformSnapshot? initialSnapshot;
  @override
  State<DouMessagePreviewApp> createState() => _PreviewState();
}

class _PreviewState extends State<DouMessagePreviewApp> {
  final fixture = DouMessagePreviewFixture();
  bool voice = false;
  late final _artifactOverride = taskArtifactDownloadProvider.overrideWith(
    (ref, owner) => fixture.downloads,
  );
  @override
  void initState() {
    super.initState();
    fixture.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    fixture.removeListener(_refresh);
    fixture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [_artifactOverride],
    child: MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      builder: (context, child) => DouLayoutHost(
        initialSnapshot: widget.initialSnapshot,
        child: TooltipVisibility(visible: false, child: child!),
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: NativeConversationBackground(
            child: DouSpecialSafeArea(
              child: Column(
                children: [
                  Text(
                    'MOCK · ${fixture.status}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11),
                  ),
                  Expanded(
                    child: ConversationPage(
                      state: ConversationState(
                        entry: const ConversationEntry(
                          sessionId: 'synthetic-preview-session',
                          ownerEpoch: 1,
                        ),
                        voiceMode: voice,
                        messages: fixture.messages,
                        activeOptionsId: fixture.selected == null
                            ? DouMessagePreviewFixture.options.id
                            : null,
                      ),
                      modelName: '合成展示模型（未连接）',
                      artifactOwner: fixture,
                      onClose: () => Navigator.of(context).maybePop(),
                      onToggle: () => setState(() => voice = !voice),
                      onSend: (_) => false,
                      onChoose: fixture.choose,
                      onRetry: () {},
                      onNotice: (_) {},
                      onModels: () {},
                      attachments: [
                        ConversationTimelineAttachment(
                          'synthetic-recording',
                          3,
                          CallRecordingControl(
                            key: const ValueKey('synthetic-recording'),
                            compact: false,
                            state: fixture.recording,
                            onPrimary: fixture.play,
                            onSave: fixture.saveRecording,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
