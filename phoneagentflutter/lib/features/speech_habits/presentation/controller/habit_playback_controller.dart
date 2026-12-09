import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';

import '../../../voice_clone/data/clone_preview_audio_session.dart';
import '../../data/ios_habit_playback.dart';
import '../../domain/habit_recording.dart';

class HabitPlaybackController extends ChangeNotifier {
  HabitPlaybackController(String owner)
    : _port = IosHabitPlayback(owner, 'habit-${++_nextId}');

  static int _nextId = 0;
  final IosHabitPlayback _port;
  AudioPlayer? _remote;
  String? _remoteSource;
  bool _remotePlaying = false;

  bool isRemotePlaying(String source) =>
      _remotePlaying && _remoteSource == source;
  Timer? _updates;
  String? active;
  int position = 0;
  bool playing = false, failed = false, _closed = false, _polling = false;
  int _generation = 0;

  Future<void> play(
    HabitRecording recording,
    HabitClip clip, {
    bool select = false,
    int resumeAtMs = 0,
  }) async {
    final generation = ++_generation;
    _remoteSource = null;
    _remotePlaying = false;
    try {
      await _releaseRemote();
      if (_closed || generation != _generation) return;
      failed = false;
      if (active != clip.id || select) {
        active = clip.id;
        final duration = clip.endMs - clip.startMs;
        final resume = !select && resumeAtMs > 0 && resumeAtMs < duration
            ? resumeAtMs
            : 0;
        position = resume;
        playing = true;
        notifyListeners();
        await _port.prepare(recording, clip, autoplay: resume == 0);
        if (resume > 0 && !_closed && generation == _generation) {
          await _port.command('seek', offset: resume);
          if (!_closed && generation == _generation) {
            await _port.command('toggle');
          }
        }
      } else {
        await _port.command('toggle');
      }
      if (_closed || generation != _generation) return;
      await _observe();
    } catch (_) {
      if (!_closed && generation == _generation) _fail();
    }
  }

  Future<void> playRemote(
    Future<Uint8List> Function() fetch,
    String mime, {
    String? sourceId,
  }) async {
    final stopped = stop();
    final generation = _generation;
    _remoteSource = sourceId;
    try {
      await stopped;
      if (_closed || generation != _generation) return;
      failed = false;
      final bytes = await fetch();
      if (_closed || generation != _generation) return;
      await prepareClonePreviewAudioSession();
      if (_closed || generation != _generation) return;
      final player = _remote = AudioPlayer();
      player.onPlayerComplete.listen((_) {
        if (!_closed && generation == _generation) {
          _remotePlaying = false;
          notifyListeners();
        }
      });
      await player.play(BytesSource(bytes, mimeType: mime));
      if (_closed || generation != _generation) return;
      _remotePlaying = player.state == PlayerState.playing;
      notifyListeners();
    } catch (_) {
      if (!_closed && generation == _generation) _fail();
    }
  }

  Future<void> seek(
    HabitRecording recording,
    HabitClip clip,
    int offset,
  ) async {
    final generation = ++_generation;
    _remoteSource = null;
    _remotePlaying = false;
    try {
      await _releaseRemote();
      if (_closed || generation != _generation) return;
      if (active != clip.id) {
        await _port.prepare(recording, clip, autoplay: false);
        if (_closed || generation != _generation) return;
        active = clip.id;
        playing = false;
      }
      position = offset;
      failed = false;
      notifyListeners();
      await _port.command('seek', offset: offset);
      if (!_closed && generation == _generation) await _observe();
    } catch (_) {
      if (!_closed && generation == _generation) _fail();
    }
  }

  Future<void> _observe() {
    _updates ??= Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => unawaited(_read()),
    );
    return _read();
  }

  Future<void> previewTone(String line, int tone) async {
    await stop();
    if (_closed) return;
    try {
      failed = false;
      await _port.previewTone(line, tone);
    } catch (_) {
      if (!_closed) _fail();
    }
  }

  Future<void> _read() async {
    if (_closed || _polling || active == null) return;
    final generation = _generation;
    _polling = true;
    try {
      final result = await _port.command('state');
      if (_closed || generation != _generation) return;
      if (result == null) {
        playing = false;
        active = null;
        _updates?.cancel();
        _updates = null;
      } else {
        position = result['positionMs'] as int? ?? 0;
        playing = result['playing'] == true;
        failed = result['failed'] == true;
      }
      notifyListeners();
    } catch (_) {
      if (!_closed && generation == _generation) _fail();
    } finally {
      _polling = false;
    }
  }

  void _fail() {
    _remoteSource = null;
    _remotePlaying = false;
    failed = true;
    playing = false;
    active = null;
    _updates?.cancel();
    _updates = null;
    notifyListeners();
  }

  void stopIfSource(String sourceId) {
    if (active == sourceId || _remoteSource == sourceId) unawaited(stop());
  }

  Future<void> stop() async {
    _generation++;
    _remoteSource = null;
    _remotePlaying = false;
    active = null;
    position = 0;
    playing = false;
    _updates?.cancel();
    _updates = null;
    if (!_closed) notifyListeners();
    await _releaseRemote();
    try {
      await _port.command('release');
    } catch (_) {
      // The account may have been cleared while the route was closing.
    }
  }

  Future<void> _releaseRemote() async {
    final instance = _remote;
    _remote = null;
    try {
      await instance?.dispose();
    } catch (_) {
      // Stop the native player independently if the remote source already closed.
    }
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(stop());
    super.dispose();
  }
}
