import 'package:flutter/services.dart';

import '../domain/habit_recording.dart';

class IosHabitPlayback {
  const IosHabitPlayback(this.owner, this.token);

  static const _channel = MethodChannel(
    'com.chaken.phoneagent/watch-recordings',
  );
  final String owner, token;

  Future<void> previewTone(String line, int tone) =>
      _channel.invokeMethod<void>('previewTone', {
        'owner': owner,
        'token': token,
        'text': line,
        'tone': tone,
      });

  Future<void> prepare(
    HabitRecording recording,
    HabitClip range, {
    required bool autoplay,
  }) => _channel.invokeMethod<void>('preparePlayback', {
    'owner': owner,
    'token': token,
    'id': recording.id,
    'start': range.startMs,
    'end': range.endMs,
    'autoplay': autoplay,
  });

  Future<Map<String, Object?>?> command(String op, {int? offset}) =>
      _channel.invokeMapMethod<String, Object?>('playback', {
        'owner': owner,
        'token': token,
        'op': op,
        'offset': ?offset,
      });
}
