import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/account_session.dart';
import '../../data/habit_watch_status_store.dart';
import '../../data/server_habit_repository.dart';
import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import '../../domain/habit_storage.dart';

class HabitController extends StateNotifier<AsyncValue<HabitLibrary>> {
  HabitController(this._repository, {this.binding, this.watchStatusStore})
    : super(const AsyncLoading()) {
    _arrivals = _repository.watchArrivals.listen(
      (_) => refresh(),
      onError: (Object _) {},
    );
    refresh();
  }

  final HabitRepository _repository;
  final Future<void>? binding;
  final HabitWatchStatusStore? watchStatusStore;
  Timer? _poll;
  int _remainingPolls = 0;
  int _publication = 0;
  bool _observing = false;
  HabitWatchConnection? _lastConfirmedWatchConnection;
  bool _readStoredWatchConnection = false;
  HabitWatchConnection? _storedWatchConnection;

  HabitWatchConnection? get watchMenuConnection =>
      state.valueOrNull?.watchConnection == HabitWatchConnection.unavailable
      ? null
      : _lastConfirmedWatchConnection;
  Future<void>? _expiryCheck;

  void observe(bool visible) {
    _observing = visible;
    if (visible) {
      _remainingPolls = 10;
      unawaited(refresh(reconcile: true));
    } else {
      _poll?.cancel();
    }
  }

  late final StreamSubscription<void> _arrivals;
  Future<void> _pending = Future.value();
  Future<void> _screeningQueue = Future.value();

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> refresh({
    String? retryRecordingId,
    bool reconcile = false,
  }) async {
    await _serialize(() async {
      if (!mounted) return;
      await _publish(prerequisite: binding);
    });
    final repository = _repository;
    if (!mounted || repository is! ServerHabitRepository || state.hasError) {
      return;
    }
    final work = _screeningQueue.then((_) async {
      if (!mounted) return;
      try {
        await repository.advance(
          poll: _observing,
          retryRecordingId: retryRecordingId,
          reconcile: reconcile || retryRecordingId != null,
          publish: _publish,
        );
      } on Exception {
        if (mounted) await _publish();
      }
      if (!mounted || !_observing || _remainingPolls <= 0) return;
      final needsPolling =
          state.value?.recordings.any(
            (row) =>
                row.status == HabitRecordingStatus.processing ||
                row.clips.any((clip) => clip.learningStatus == 'processing'),
          ) ??
          false;
      if (!needsPolling) return;
      _poll?.cancel();
      final delay = 2 + (10 - _remainingPolls) * 2;
      _poll = Timer(Duration(seconds: delay), () {
        _remainingPolls--;
        unawaited(refresh());
      });
    });
    _screeningQueue = work.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    await work;
  }

  Future<void> _publish({Future<void>? prerequisite}) async {
    final publication = ++_publication;
    final next = await AsyncValue.guard(() async {
      await prerequisite;
      return _repository.load();
    });
    if (!mounted || publication != _publication) return;
    final library = next.valueOrNull;
    final confirmed = switch (library?.watchConnection) {
      HabitWatchConnection.unpaired => HabitWatchConnection.unpaired,
      HabitWatchConnection.missingApp => HabitWatchConnection.missingApp,
      HabitWatchConnection.connected ||
      HabitWatchConnection.disconnected => HabitWatchConnection.connected,
      null when library?.watchConnected == true =>
        HabitWatchConnection.connected,
      _ => null,
    };
    final store = watchStatusStore;
    if (confirmed == null &&
        store != null &&
        !_readStoredWatchConnection &&
        _lastConfirmedWatchConnection == null &&
        library?.watchConnection != HabitWatchConnection.unavailable) {
      try {
        final stored = await store.read();
        if (!mounted || publication != _publication) return;
        _readStoredWatchConnection = true;
        _storedWatchConnection = stored;
        _lastConfirmedWatchConnection = stored;
      } on Exception {
        // Preference access can fail without affecting the live library.
      }
    }

    if (!mounted || publication != _publication) return;
    if (confirmed != null) _lastConfirmedWatchConnection = confirmed;
    state = next;
    if (confirmed != null &&
        confirmed != _storedWatchConnection &&
        store != null) {
      try {
        await store.write(confirmed);
        _storedWatchConnection = confirmed;
      } on Exception {
        // The current controller keeps the confirmed status in memory.
      }
    }
  }

  Future<HabitWatchSyncReceipt> sync() async {
    final requested = await _repository.requestWatchSync();
    if (_repository is ServerHabitRepository) {
      unawaited(refresh());
    } else {
      await refresh();
    }
    return requested;
  }

  Future<HabitStorageOverview> storageOverview() async {
    await binding;
    if (!mounted || _repository is! ServerHabitRepository) {
      throw ApiFailure.unavailable;
    }
    return _repository.storageOverview();
  }

  Future<HabitStorageCleanup> setRetentionDays(int days) =>
      _manageStorage((repository) => repository.setRetentionDays(days));

  Future<HabitStorageCleanup> clearLearned(HabitStorageOverview confirmed) =>
      _manageStorage((repository) => repository.clearLearned(confirmed));

  Future<void> checkExpired() =>
      _expiryCheck ??= _checkExpired().whenComplete(() => _expiryCheck = null);

  Future<void> _checkExpired() async {
    if (_repository is! ServerHabitRepository) return;
    try {
      await _manageStorage((repository) => repository.checkExpired());
    } on Object {
      // Retry on the next approved lifecycle trigger.
    }
  }

  Future<HabitStorageCleanup> _manageStorage(
    Future<HabitStorageCleanup> Function(ServerHabitRepository) operation,
  ) async {
    await binding;
    final repository = _repository;
    if (!mounted || repository is! ServerHabitRepository) {
      throw ApiFailure.unavailable;
    }
    final result = await operation(repository);
    if (mounted && result.releasedBytes > 0) await _publish();
    return result;
  }

  Future<void> setAssociation(HabitClip clip, HabitAssociation association) =>
      _serialize(() async {
        if (!mounted) return;
        final repository = _repository;
        if (repository is ServerHabitRepository) {
          try {
            await repository.select(clip, association);
          } finally {
            await _publish();
            if (mounted && _observing) {
              _remainingPolls = 10;
              unawaited(refresh(reconcile: true));
            }
          }
          return;
        }
        final library = await _repository.load();
        if (!library.recordings.any(
          (r) => r.clips.any((c) => c.id == clip.id),
        )) {
          return;
        }
        final contact = association.contact;
        final updated = contact == null
            ? association
            : HabitAssociation(
                contact: contact,
                speaker: library.association(clip).speaker,
              );
        await _save(
          library.copyWith(
            associations: {...library.associations, clip.id: updated},
          ),
        );
      });

  Future<bool> correctSpeaker(
    HabitClip clip,
    String phone,
    HabitSpeaker speaker,
  ) => _serialize(() async {
    if (!mounted) return false;
    final library = await _repository.load();
    final contact = library.association(clip).contact;
    if (!mounted ||
        contact?.phone != phone ||
        !library.clipsFor(phone).any((part) => part.clip.id == clip.id)) {
      return false;
    }
    await _save(
      library.copyWith(
        associations: {
          ...library.associations,
          clip.id: HabitAssociation(contact: contact, speaker: speaker),
        },
      ),
    );
    return true;
  });

  Future<HabitProfileSave> edit(
    HabitContact previous,
    HabitContact contact,
    List<String> traits,
    List<HabitToneTag> tones, {
    Set<int>? changedTraits,
    bool updateToneTags = true,
  }) => _serialize(() async {
    if (!mounted) return HabitProfileSave.unavailable;
    final repository = _repository;
    if (repository is ServerHabitRepository) {
      try {
        await repository.updateContact(previous, contact, {
          for (final (i, key) in habitFieldKeys.indexed)
            if (changedTraits == null || changedTraits.contains(i))
              key: traits[i],
        }, updateToneTags ? tones : null);
      } on ApiHttpFailure catch (error) {
        if (error.statusCode == 409 && contact.phone != previous.phone) {
          try {
            await repository.api.profile(contact.phone);
            return HabitProfileSave.duplicateNumber;
          } on ApiHttpFailure catch (lookup) {
            if (lookup.statusCode != 404) rethrow;
          }
        }
        rethrow;
      }
      if (!mounted) return HabitProfileSave.unavailable;
      await _publish();
      return HabitProfileSave.saved;
    }
    final library = await _repository.load();
    if (!mounted || library.clipsFor(previous.phone).isEmpty) {
      return HabitProfileSave.unavailable;
    }
    if (contact.phone != previous.phone &&
        library.clipsFor(contact.phone).isNotEmpty) {
      return HabitProfileSave.duplicateNumber;
    }
    final edits = {...library.edits}..remove(previous.phone);
    final toneEdits = {...library.toneEdits}..remove(previous.phone);
    await _save(
      library.copyWith(
        edits: {...edits, contact.phone: traits},
        toneEdits: {...toneEdits, contact.phone: tones},
        associations: {
          ...library.associations,
          for (final part in library.clipsFor(previous.phone))
            part.clip.id: HabitAssociation(
              contact: contact,
              speaker: library.association(part.clip).speaker,
            ),
        },
      ),
    );
    return HabitProfileSave.saved;
  });

  Future<void> deleteContact(HabitContact contact) => _serialize(() async {
    if (!mounted) return;
    final repository = _repository;
    if (repository is ServerHabitRepository) {
      try {
        await repository.deleteProfile(contact);
      } finally {
        if (mounted) {
          await _publish();
          unawaited(refresh(reconcile: true));
        }
      }
      return;
    }
    final library = await _repository.load();
    final edits = {...library.edits}..remove(contact.phone);
    final toneEdits = {...library.toneEdits}..remove(contact.phone);
    await _save(
      library.copyWith(
        edits: edits,
        toneEdits: toneEdits,
        associations: {
          ...library.associations,
          for (final part in library.clipsFor(contact.phone))
            part.clip.id: const HabitAssociation(skipped: true),
        },
      ),
    );
  });

  Future<void> _save(HabitLibrary updated) async {
    await _repository.save(updated);
    if (mounted) state = AsyncData(updated);
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_arrivals.cancel());
    super.dispose();
  }
}
