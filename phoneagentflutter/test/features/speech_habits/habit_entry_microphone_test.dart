import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart'
    show loginEpochProvider;
import 'package:phone_agent/core/storage/app_local_storage.dart';
import 'package:phone_agent/features/speech_habits/domain/habit_library.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_providers.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_entry_page.dart';

void main() {
  testWidgets(
    'entry requests iPhone microphone once and a refusal still allows sync',
    (tester) async {
      const channel = MethodChannel('phone_agent/permissions');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return 'blocked';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(
        AppLocalStorage.channel,
        (_) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(AppLocalStorage.channel, null),
      );

      final repository = _Recordings();
      final container = ProviderContainer(
        overrides: [
          loginEpochProvider.overrideWithValue(1),
          habitOwnerProvider.overrideWithValue('test-owner'),
          habitEntryReadyProvider.overrideWith((_) async => true),
          habitOwnerBindingProvider.overrideWith((_) async {}),
          habitRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HabitEntryPage()),
        ),
      );
      await tester.pumpAndSettle();

      final expectedRequests = supportsSpeechHabits ? 1 : 0;
      expect(calls, hasLength(expectedRequests));
      if (supportsSpeechHabits) {
        expect(calls.single.method, 'resolve');
        expect(calls.single.arguments, {
          'permission': 'microphone',
          'request': true,
        });
      }

      await tester.tap(find.text('同步录音'));
      await tester.pumpAndSettle();
      expect(repository.syncs, 1);
      expect(find.text('没有新录音'), findsOneWidget);
      expect(calls, hasLength(expectedRequests));
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}

class _Recordings extends Fake implements HabitRepository {
  int syncs = 0;

  @override
  Stream<void> get watchArrivals => const Stream.empty();

  @override
  Future<HabitLibrary> load() async => HabitLibrary(
    watchConnection: HabitWatchConnection.connected,
    watchSync: syncs == 0
        ? null
        : HabitWatchSyncProgress(
            HabitWatchSyncPhase.empty,
            0,
            0,
            id: 'batch-$syncs',
            emptyNoticeEligible: true,
          ),
  );

  @override
  Future<HabitWatchSyncReceipt> requestWatchSync() async {
    ++syncs;
    return (status: HabitWatchSync.requested, batchId: 'batch-$syncs');
  }
}
