import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/audio/audio_playback_focus.dart';
import 'package:phone_agent/features/voice_clone/data/focused_clone_preview_player.dart';
import 'package:phone_agent/features/voice_clone/data/plugin_clone_preview_player.dart';

class NativePlayer extends Fake implements AudioPlayer {
  final events = StreamController<AudioEvent>.broadcast();
  final positions = StreamController<Duration>.broadcast();
  final started = Completer<void>();
  final seeks = <Duration>[];
  @override
  Stream<AudioEvent> get eventStream => events.stream;
  @override
  Stream<Duration> get onPositionChanged => positions.stream;
  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    started.complete();
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'native progress and seek pass through only while owning audio focus',
    () async {
      final native = NativePlayer();
      final plugin = PluginClonePreviewPlayer(
        create: () => native,
        prepareSession: () async {},
      );
      var current = true;
      final focus = AudioPlaybackFocus();
      final player = FocusedClonePreviewPlayer(
        plugin,
        focus,
        isCurrent: () => current,
      );
      final positions = <Duration>[];
      final subscription = player.positions.listen(positions.add);
      await player.seek(const Duration(seconds: 1));
      expect(native.seeks, isEmpty);
      final playback = player.play(Uint8List.fromList([1, 2]));
      await native.started.future;
      native.positions.add(const Duration(milliseconds: 1250));
      await pumpEventQueue();
      expect(positions, [const Duration(milliseconds: 1250)]);
      await player.seek(const Duration(seconds: 2));
      expect(native.seeks, [const Duration(seconds: 2)]);
      current = false;
      await player.seek(const Duration(seconds: 3));
      expect(native.seeks.length, 1);
      native.events.add(const AudioEvent(eventType: AudioEventType.complete));
      await playback;
      expect(focus.active, isNull);
      native.positions.add(const Duration(seconds: 5));
      await pumpEventQueue();
      expect(positions.length, 1);
      await subscription.cancel();
      await player.close();
      await native.events.close();
      await native.positions.close();
    },
  );
}
