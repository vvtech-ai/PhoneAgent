import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/speech_habits/data/api_habit_recordings.dart';
import 'package:phone_agent/features/speech_habits/data/habit_preview_cache.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_playback_controller.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_providers.dart';
import 'package:phone_agent/features/speech_habits/presentation/widgets/habit_server_tone_preview.dart';
import 'package:phone_agent/features/speech_habits/presentation/widgets/habit_surface.dart';

class _Playback extends HabitPlaybackController {
  _Playback() : super('test');

  String? source;
  final plays = <String?>[];

  @override
  bool isRemotePlaying(String source) => this.source == source;

  @override
  Future<void> playRemote(
    Future<Uint8List> Function() fetch,
    String mime, {
    String? sourceId,
  }) async {
    plays.add(sourceId);
    source = sourceId;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    source = null;
    notifyListeners();
  }
}

void main() {
  testWidgets('highlights the direction and exposes one full-card action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final playback = _Playback();
    const sentence = '周总，我先说结论，周四能给您看。如果您方便，我可以把整理好的完整资料一起发给您。';
    const text = '[平稳、放慢]$sentence';
    final audio = Uint8List.fromList([1]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          habitToneVoiceProvider.overrideWith(
            (_) async => (
              model: 'drama',
              version: 'voice',
              type: HabitCloneType.professional,
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showHabitServerTonePreview(
                  context,
                  playback,
                  (_, _, _) async => HabitPreview(text, audio, audio),
                  isCurrent: () => context.mounted,
                ),
                child: const Text('打开试听'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开试听'));
    await tester.pumpAndSettle();

    final line = tester.widget<Text>(find.text(text));
    final spans = (line.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans[1].text, '[平稳、放慢]');
    expect(spans[1].style?.color, habitBlue);
    expect(spans[2].text, sentence);
    expect(tester.getSize(find.text(text)).height, greaterThan(24));
    expect(spans[2].style?.color, isNull);

    final tuned = find.bySemanticsLabel('播放「模仿语气」');
    expect(tuned, findsOneWidget);
    expect(playback.plays, isEmpty);
    final bounds = tester.getRect(tuned);
    await tester.tapAt(bounds.bottomRight - const Offset(20, 12));
    await tester.pumpAndSettle();
    expect(playback.source, '模仿语气');

    final plain = find.bySemanticsLabel('播放「不模仿语气」');
    expect(plain, findsOneWidget);
    await tester.tap(find.text('不模仿语气'));
    await tester.pumpAndSettle();
    expect(playback.source, '不模仿语气');
    expect(playback.plays, ['模仿语气', '不模仿语气']);

    final stop = find.bySemanticsLabel('停止「不模仿语气」');
    expect(stop, findsOneWidget);
    await tester.tap(stop);
    await tester.pumpAndSettle();
    expect(playback.source, isNull);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    semantics.dispose();
  });
}
