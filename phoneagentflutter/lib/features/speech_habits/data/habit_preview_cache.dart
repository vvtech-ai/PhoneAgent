import 'dart:convert';
import 'dart:typed_data';

import '../../../core/network/account_session.dart';

typedef HabitPreviewKey = ({
  String phone,
  String profile,
  String model,
  String voice,
  String mode,
});

class HabitPreview {
  const HabitPreview(this.text, this.tuned, this.plain);

  final String text;
  final Uint8List tuned, plain;

  int get bytes => tuned.lengthInBytes + plain.lengthInBytes + text.length * 2;

  static HabitPreview parse(Map<String, dynamic> response) {
    final text = response['text'];
    final clips = response['clips'];
    if (text is! String || text.trim().isEmpty || clips is! List) {
      throw ApiFailure.invalidResponse;
    }
    return HabitPreview(text, _clip(clips, 'tuned'), _clip(clips, 'plain'));
  }

  static Uint8List _clip(List clips, String kind) {
    final row = clips
        .whereType<Map>()
        .where((clip) => clip['kind'] == kind && clip['mime'] == 'audio/mpeg')
        .firstOrNull;
    final audio = row?['audio'];
    if (audio is! String || audio.isEmpty || audio.length > 12 * 1024 * 1024) {
      throw ApiFailure.invalidResponse;
    }
    final bytes = base64Decode(audio);
    if (bytes.isEmpty) throw ApiFailure.invalidResponse;
    return bytes;
  }

  static Future<HabitPreview> request(
    Future<Map<String, dynamic>> Function() fetch, {
    String? refreshFrom,
    required bool Function() isCurrent,
  }) async {
    String comparable(String line) => line
        .replaceFirst(RegExp(r'\[[^\[\]]*\]'), '')
        .replaceAll(RegExp(r'[\p{P}\p{Z}\s]+', unicode: true), '');
    final previous = refreshFrom == null ? null : comparable(refreshFrom);
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!isCurrent()) throw ApiFailure.sessionChanged;
      final preview = parse(await fetch());
      if (previous == null || comparable(preview.text) != previous) {
        return preview;
      }
    }
    throw ApiFailure.invalidResponse;
  }
}

class HabitPreviewCache {
  HabitPreviewCache({Duration Function()? elapsed})
    : _elapsed = elapsed ?? _clock();

  static const _ttl = Duration(minutes: 30);
  static const _maxBytes = 24 * 1024 * 1024;
  static const _maxEntries = 16;

  final Duration Function() _elapsed;
  final _entries =
      <HabitPreviewKey, ({HabitPreview preview, Duration expires})>{};
  final _pending = <(HabitPreviewKey, String?), Future<HabitPreview>>{};
  int _bytes = 0;

  static Duration Function() _clock() {
    final clock = Stopwatch()..start();
    return () => clock.elapsed;
  }

  Future<HabitPreview> load(
    HabitPreviewKey key, {
    String? refreshFrom,
    required bool Function() isCurrent,
    required Future<HabitPreview> Function() generate,
  }) {
    final now = _elapsed();
    for (final expired in _entries.keys.toList()) {
      if (_entries[expired]!.expires <= now) _remove(expired);
    }
    if (refreshFrom == null) {
      final entry = _entries.remove(key);
      if (entry != null) {
        _entries[key] = entry;
        return Future.value(entry.preview);
      }
    }
    final request = (key, refreshFrom);
    final pending = _pending[request];
    if (pending != null) return pending;
    late final Future<HabitPreview> operation;
    operation = Future<HabitPreview>.microtask(() async {
      try {
        if (!identical(operation, _pending[request]) || !isCurrent()) {
          throw ApiFailure.sessionChanged;
        }
        final preview = await generate();
        if (!identical(operation, _pending[request]) || !isCurrent()) {
          throw ApiFailure.sessionChanged;
        }
        if (refreshFrom != null || !_entries.containsKey(key)) {
          _remove(key);
          if (preview.bytes <= _maxBytes) {
            _entries[key] = (preview: preview, expires: _elapsed() + _ttl);
            _bytes += preview.bytes;
            while (_bytes > _maxBytes || _entries.length > _maxEntries) {
              _remove(_entries.keys.first);
            }
          }
        }
        return preview;
      } finally {
        if (identical(operation, _pending[request])) _pending.remove(request);
      }
    });
    _pending[request] = operation;
    return operation;
  }

  void invalidate(String phone) {
    for (final key
        in _entries.keys.where((key) => key.phone == phone).toList()) {
      _remove(key);
    }
    _pending.removeWhere((request, _) => request.$1.phone == phone);
  }

  void clear() {
    _entries.clear();
    _pending.clear();
    _bytes = 0;
  }

  void _remove(HabitPreviewKey key) {
    _bytes -= _entries.remove(key)?.preview.bytes ?? 0;
  }
}
