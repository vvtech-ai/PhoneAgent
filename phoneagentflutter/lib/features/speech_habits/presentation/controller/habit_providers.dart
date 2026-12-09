import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/certified_recording_providers.dart';
import '../../../../app/business_providers.dart'
    show accountApiProvider, loginEpochProvider;
import '../../data/api_habit_recordings.dart';
import '../../data/habit_watch_status_store.dart';
import '../../data/habit_preview_cache.dart';
import '../../data/server_habit_repository.dart';
import '../../../auth/presentation/controller/auth_providers.dart';
import '../../../auth/presentation/controller/session_controller.dart';
import '../../data/ios_habit_repository.dart';
import '../../data/mock_habit_learning.dart';
import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import 'habit_controller.dart';

bool get supportsSpeechHabits =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

final habitOwnerProvider = Provider<String>((ref) {
  final session = ref.watch(sessionControllerProvider).session;
  if (session == null) return '';
  final environment = ref.watch(appConfigProvider).environment?.name;
  return sha256
      .convert(utf8.encode('watch-recording:$environment:${session.accountId}'))
      .toString();
});

final habitOwnerBindingProvider = FutureProvider<void>((ref) async {
  if (!supportsSpeechHabits) return;
  ref.watch(loginEpochProvider);
  final phase = ref.watch(
    sessionControllerProvider.select((state) => state.phase),
  );
  final owner = ref.watch(habitOwnerProvider);
  if (phase == SessionPhase.restoring) return;
  await IosHabitRepository.bindOwner(owner);
});

// Stay alive across contact routes, but dispose on login or account changes.
final habitPreviewCacheProvider = Provider<HabitPreviewCache>((ref) {
  ref.watch(habitOwnerProvider);
  ref.watch(loginEpochProvider);
  final cache = HabitPreviewCache();
  ref.onDispose(cache.clear);
  return cache;
});

final habitRepositoryProvider = Provider.autoDispose<HabitRepository>((ref) {
  final local = IosHabitRepository(ref.watch(habitOwnerProvider));
  if (local.owner.isEmpty || !supportsSpeechHabits) return local;
  ref.watch(loginEpochProvider);
  final repository = ServerHabitRepository(
    local,
    ApiHabitRecordings(ref.watch(accountApiProvider)),
    ref.watch(certifiedRecordingRepositoryProvider),
    onPreviewInvalidated: ref.watch(habitPreviewCacheProvider).invalidate,
  );
  ref.onDispose(repository.close);
  return repository;
});

final habitEntryReadyProvider = FutureProvider.autoDispose<bool>((ref) async {
  if (!supportsSpeechHabits || ref.watch(habitOwnerProvider).isEmpty) {
    return false;
  }
  ref.watch(loginEpochProvider);
  final api = ref.watch(accountApiProvider);
  final local = ref.watch(certifiedRecordingRepositoryProvider);
  if ((await local.read()).recording != null) return true;
  final reference = await ApiHabitRecordings(api).checkReference();
  return reference?.isValid == true;
});

final habitToneVoiceProvider =
    FutureProvider.autoDispose<HabitPreviewEligibility>((ref) async {
      ref.watch(loginEpochProvider);
      final repository = ref.watch(habitRepositoryProvider);
      if (repository is! ServerHabitRepository) {
        throw StateError('Server audition is unavailable');
      }
      return repository.api.previewEligibility();
    });

final habitControllerProvider =
    StateNotifierProvider.autoDispose<
      HabitController,
      AsyncValue<HabitLibrary>
    >((ref) {
      final owner = ref.watch(habitOwnerProvider);
      return HabitController(
        ref.watch(habitRepositoryProvider),
        binding: ref.watch(habitOwnerBindingProvider.future),
        watchStatusStore: supportsSpeechHabits && owner.isNotEmpty
            ? HabitWatchStatusStore(owner)
            : null,
      );
    });

final habitLearningProvider = Provider<HabitLearning>(
  (_) => const MockHabitLearning(),
);

final habitSessionUploadProvider = Provider.autoDispose<void>((ref) {
  if (!supportsSpeechHabits || ref.watch(habitOwnerProvider).isEmpty) return;
  final session = ref.read(sessionControllerProvider.notifier);
  final removeReleaseListener = session.addReleaseListener(() async {
    try {
      await IosHabitRepository.bindOwner('');
    } on PlatformException {
      // Account release continues if the auxiliary Watch bridge is unavailable.
    } on MissingPluginException {
      // No native bridge exists in widget fixtures.
    }
  });
  ref.onDispose(removeReleaseListener);
  final controller = ref.watch(habitControllerProvider.notifier);
  unawaited(controller.checkExpired());
  final lifecycle = AppLifecycleListener(
    onResume: () {
      unawaited(controller.refresh());
      unawaited(controller.checkExpired());
    },
  );
  ref.onDispose(lifecycle.dispose);
});

final habitScreeningObservationProvider = Provider.autoDispose<void>((ref) {
  final controller = ref.watch(habitControllerProvider.notifier);
  var active = true;
  scheduleMicrotask(() {
    if (active) controller.observe(true);
  });
  ref.onDispose(() {
    active = false;
    controller.observe(false);
  });
});

final habitProfileProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, phone) {
      final repository = ref.watch(habitRepositoryProvider);
      if (repository is! ServerHabitRepository) return null;
      ref.watch(
        habitControllerProvider.select(
          (state) => state.value
              ?.clipsFor(phone)
              .map(
                (part) =>
                    '${part.clip.serverId}:${part.clip.version}:${part.clip.learningStatus}',
              )
              .join(','),
        ),
      );
      return repository.api.profile(phone);
    });

final habitRemoteRecordingProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, int>((ref, id) {
      final repository = ref.watch(habitRepositoryProvider);
      return repository is ServerHabitRepository
          ? repository.api.recording(id)
          : null;
    });

typedef HabitTranscriptRequest = ({
  String recordingId,
  String phone,
  int partId,
  int version,
  int durationMs,
  String? status,
});

final habitOwnerTranscriptProvider = FutureProvider.autoDispose
    .family<List<HabitOwnerLine>, HabitTranscriptRequest>((ref, query) {
      final repository = ref.watch(habitRepositoryProvider);
      return repository is ServerHabitRepository
          ? repository.ownerTranscript(
              recordingId: query.recordingId,
              partId: query.partId,
              phone: query.phone,
              version: query.version,
              durationMs: query.durationMs,
            )
          : const <HabitOwnerLine>[];
    });
