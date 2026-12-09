import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/agent_context_providers.dart';
import '../../../../app/business_providers.dart' show loginEpochProvider;
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../conversation/domain/tools/conversation_permission.dart';
import '../../../voice_clone/presentation/pages/clone_creation_route.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_surface.dart';
import 'habit_home_page.dart';

class HabitEntryPage extends ConsumerStatefulWidget {
  const HabitEntryPage({super.key});

  @override
  ConsumerState<HabitEntryPage> createState() => _HabitEntryPageState();
}

class _HabitEntryPageState extends ConsumerState<HabitEntryPage> {
  late final int? epoch = ref.read(loginEpochProvider);
  bool openingClone = false;

  @override
  void initState() {
    super.initState();
    if (!supportsSpeechHabits || epoch == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_requestMicrophoneForWatchSetup());
    });
  }

  Future<void> _requestMicrophoneForWatchSetup() async {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        epoch != ref.read(loginEpochProvider)) {
      return;
    }
    try {
      await ref
          .read(conversationPermissionSourceProvider)
          .resolve(ConversationPermission.microphone, request: true);
    } catch (_) {
      // Watch setup is optional for viewing or syncing existing recordings.
    }
  }

  Future<void> _clone() async {
    if (openingClone) return;
    setState(() => openingClone = true);
    var opened = false;
    try {
      opened = await openCurrentModelClone(context);
    } finally {
      if (mounted && epoch == ref.read(loginEpochProvider)) {
        setState(() => openingClone = false);
        if (opened) ref.invalidate(habitEntryReadyProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (epoch != ref.watch(loginEpochProvider)) {
      return const HabitSurface(title: '说话习惯', children: []);
    }
    final state = ref.watch(habitEntryReadyProvider);
    if (!state.isLoading && !state.hasError && state.value == true) {
      return const HabitHomePage();
    }
    final loading = state.isLoading;
    final failed = state.hasError;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: NativePageBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NativePageHeader(
                title: '说话习惯',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: loading
                              ? const CircularProgressIndicator()
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      failed ? '暂时无法检查本人认证录音' : '连说话方式也像你',
                                      style: const TextStyle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.w700,
                                        height: 1.3,
                                      ),
                                    ),
                                    if (!failed) ...[
                                      const SizedBox(height: 12),
                                      const Text(
                                        '让 AI 用你的声音打电话，也学会你跟不同的人怎么说话。首版录音通过 Apple Watch 同步。',
                                        style: TextStyle(
                                          color: habitMuted,
                                          height: 1.65,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      const Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: '* ',
                                              style: TextStyle(
                                                color: Color(0xffb42334),
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            TextSpan(text: '需先进行声音克隆，并在完成后勾选'),
                                            TextSpan(
                                              text: '保存本人认证录音',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            TextSpan(text: '。'),
                                          ],
                                        ),
                                        style: TextStyle(
                                          color: Color(0xff111111),
                                          fontSize: 12,
                                          height: 1.65,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!loading)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                  child: HabitButton(
                    failed ? '重试' : '去克隆声音',
                    onPressed: openingClone
                        ? null
                        : failed
                        ? () => ref.invalidate(habitEntryReadyProvider)
                        : _clone,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
