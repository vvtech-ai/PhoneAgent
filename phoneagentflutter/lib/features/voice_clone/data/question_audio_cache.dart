import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Stores one verified PCM utterance per prompt and effective TTS configuration.
/// One instance coordinates writers and playback leases for the device directory.
class QuestionAudioCache {
  QuestionAudioCache(this.directory, {this.capacityBytes = 10000000});

  final Future<Directory> Function() directory;
  final int capacityBytes;
  static const _digestBytes = 32;
  static final _entryName = RegExp(r'(?:^|/)[a-f0-9]{64}\.pcm$');
  final _readers = <String, int>{};
  Future<void> _operations = Future<void>.value();
  bool _writing = false;

  static String key(Uri endpoint, String text, String modelId, String voice) =>
      sha256
          .convert(
            utf8.encode(
              jsonEncode([
                'pcm16le-mono-24000-v1',
                endpoint.toString(),
                text,
                modelId,
                voice,
              ]),
            ),
          )
          .toString();

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _operations.then((_) => operation());
    _operations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<CachedQuestionAudio?> open(String key) => _serial(() async {
    try {
      final root = await directory();
      final file = File('${root.path}/$key.pcm');
      if (!await file.exists()) return null;
      final size = await file.length();
      final length = size - _digestBytes;
      if (length <= 0 ||
          length.isOdd ||
          size > capacityBytes ||
          !await _verified(file, length)) {
        if (!_readers.containsKey(file.path)) await file.delete();
        return null;
      }
      try {
        await file.setLastModified(DateTime.now());
      } on FileSystemException {
        // The file can still be played if updating its access order fails.
      }
      _readers.update(file.path, (count) => count + 1, ifAbsent: () => 1);
      return CachedQuestionAudio._(file, length, () {
        final remaining = _readers[file.path]! - 1;
        if (remaining == 0) {
          _readers.remove(file.path);
        } else {
          _readers[file.path] = remaining;
        }
      });
    } catch (_) {
      return null;
    }
  });

  Future<bool> _verified(File file, int length) async {
    final reader = await file.open();
    final List<int> expected;
    try {
      await reader.setPosition(length);
      expected = await reader.read(_digestBytes);
    } finally {
      await reader.close();
    }
    final actual = await sha256.bind(file.openRead(0, length)).first;
    return actual.toString() == Digest(expected).toString();
  }

  Future<QuestionAudioWrite?> begin(String key) => _serial(() async {
    if (_writing) return null;
    try {
      final root = await (await directory()).create(recursive: true);
      final pending = File('${root.path}/pending.pcm.tmp');
      if (await pending.exists()) await pending.delete();
      final used = await _usedBytes(root);
      final output = await pending.open(mode: FileMode.writeOnly);
      _writing = true;
      return QuestionAudioWrite._(this, root, key, pending, output, used);
    } catch (_) {
      return null;
    }
  });

  Stream<File> _entries(Directory root) => root
      .list(followLinks: false)
      .where((item) => item is File && _entryName.hasMatch(item.path))
      .cast<File>();

  Future<int> _usedBytes(Directory root) async {
    var used = 0;
    await for (final file in _entries(root)) {
      used += await file.length();
    }
    return used;
  }

  Future<bool> _append(QuestionAudioWrite write, Uint8List bytes) => _serial(
    () async {
      final required = write._length + bytes.length + _digestBytes;
      if (required > capacityBytes) return false;
      if (write._used + required > capacityBytes) {
        final candidates = <({File file, FileStat stat})>[];
        write._used = 0;
        var reclaimable = 0;
        await for (final file in _entries(write.root)) {
          final stat = await file.stat();
          write._used += stat.size;
          if (!_readers.containsKey(file.path)) {
            candidates.add((file: file, stat: stat));
            reclaimable += stat.size;
          }
        }
        if (write._used + required - reclaimable > capacityBytes) return false;
        candidates.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
        for (final entry in candidates) {
          if (write._used + required <= capacityBytes) break;
          await entry.file.delete();
          write._used -= entry.stat.size;
        }
      }
      if (write._used + required > capacityBytes) return false;
      await write.output.writeFrom(bytes);
      write._length += bytes.length;
      return true;
    },
  );

  Future<void> _finish(QuestionAudioWrite write, bool publish) =>
      _serial(() async {
        try {
          await write.output.close();
          if (publish && write._length > 0 && write._length.isEven) {
            final target = File('${write.root.path}/${write.key}.pcm');
            if (!await target.exists()) {
              final digest = await sha256.bind(write.pending.openRead()).first;
              await write.pending.writeAsBytes(
                digest.bytes,
                mode: FileMode.append,
                flush: true,
              );
              await write.pending.rename(target.path);
            }
          }
        } catch (_) {
          // Cache failures do not turn a completed prompt into a failed prompt.
        } finally {
          try {
            if (await write.pending.exists()) await write.pending.delete();
          } on FileSystemException {
            // The next writer removes an interrupted temporary file.
          } finally {
            _writing = false;
          }
        }
      });
}

class CachedQuestionAudio {
  CachedQuestionAudio._(this._file, this._length, this._release);
  final File _file;
  final int _length;
  final void Function() _release;
  bool _closed = false;

  Stream<Uint8List> read() async* {
    final input = await _file.open();
    try {
      var remaining = _length;
      while (remaining > 0) {
        final chunk = await input.read(remaining.clamp(0, 32 * 1024));
        if (chunk.isEmpty) throw const FileSystemException('Incomplete audio');
        remaining -= chunk.length;
        yield chunk;
      }
    } finally {
      await input.close();
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _release();
  }
}

class QuestionAudioWrite {
  QuestionAudioWrite._(
    this.cache,
    this.root,
    this.key,
    this.pending,
    this.output,
    this._used,
  );
  final QuestionAudioCache cache;
  final Directory root;
  final String key;
  final File pending;
  final RandomAccessFile output;
  int _used, _length = 0, _queuedBytes = 0;
  bool _failed = false;
  Future<void> _queue = Future<void>.value();
  Future<void>? _closing;

  void append(Uint8List bytes) {
    if (_failed || _closing != null) return;
    if (_queuedBytes + bytes.length > 512 * 1024) {
      _failed = true;
      return;
    }
    _queuedBytes += bytes.length;
    _queue = _queue.then((_) async {
      try {
        if (!_failed && !await cache._append(this, bytes)) _failed = true;
      } catch (_) {
        _failed = true;
      } finally {
        _queuedBytes -= bytes.length;
      }
    });
  }

  Future<void> finish({required bool publish}) {
    if (!publish) _failed = true;
    return _closing ??= _queue.then((_) => cache._finish(this, !_failed));
  }
}
