import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:phone_agent/app/contact_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/contacts/domain/contact_records.dart';
import 'package:phone_agent/features/speech_habits/data/habit_watch_status_store.dart';
import 'package:phone_agent/features/speech_habits/data/ios_habit_repository.dart';
import 'package:phone_agent/features/speech_habits/data/mock_habit_learning.dart';
import 'package:phone_agent/features/speech_habits/domain/habit_library.dart';
import 'package:phone_agent/features/speech_habits/domain/habit_recording.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_controller.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_providers.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_watch_sync_controller.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_home_page.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_profile_page.dart';

import 'package:phone_agent/features/speech_habits/presentation/widgets/habit_contact_sheet.dart';
import 'package:phone_agent/features/speech_habits/presentation/widgets/habit_surface.dart';

import 'habit_render_preview.dart';

void main() {
  test('zero-new guidance requires an empty result from the Watch', () {
    const request = HabitWatchSyncRequest(
      number: 1,
      receipt: (status: HabitWatchSync.requested, batchId: 'current-batch'),
    );
    final unknownCount = HabitWatchSyncProgress.fromMap({'phase': 'complete'});
    expect(request.feedback(HabitLibrary(watchSync: unknownCount)), isNull);

    final missingReceived = HabitWatchSyncProgress.fromMap({
      'phase': 'empty',
      'total': 0,
      'id': 'current-batch',
    });
    expect(missingReceived, isNull);

    final missingBatch = HabitWatchSyncProgress.fromMap({
      'phase': 'empty',
      'received': 0,
      'total': 0,
    });
    expect(request.feedback(HabitLibrary(watchSync: missingBatch)), isNull);

    final background = HabitWatchSyncProgress.fromMap({
      'phase': 'empty',
      'received': 0,
      'total': 0,
      'id': 'current-batch',
    });
    expect(request.feedback(HabitLibrary(watchSync: background)), isNull);

    final empty = HabitWatchSyncProgress.fromMap({
      'phase': 'empty',
      'received': 0,
      'total': 0,
      'id': 'current-batch',
      'emptyNoticeEligible': true,
    });
    final connected = HabitLibrary(
      watchSync: empty,
      watchConnection: HabitWatchConnection.connected,
    );
    expect(request.feedback(connected)?.empty, isTrue);
    expect(
      request.feedback(
        HabitLibrary(
          watchSync: empty,
          watchConnection: HabitWatchConnection.disconnected,
        ),
      ),
      isNull,
    );
    expect(const HabitWatchSyncRequest().feedback(connected), isNull);

    const newer = HabitWatchSyncRequest(
      number: 2,
      receipt: (status: HabitWatchSync.requested, batchId: 'next-batch'),
    );
    expect(newer.feedback(connected), isNull);
  });

  final sample = HabitRecording(
    id: 'watch-sample',
    name: 'Watch_sample.m4a',
    path: '',
    startedAt: DateTime.utc(2026, 11, 24, 1, 41),
    durationMs: 23001,
    source: 'Apple Watch',
  );

  test(
    'Watch status survives controller recreation and stays account scoped',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const ownerStore = HabitWatchStatusStore('owner-a');
      final repository = _LibraryRepository(sample, includeLearnedSample: false)
        ..library = const HabitLibrary(
          watchConnection: HabitWatchConnection.disconnected,
        );
      final first = HabitController(repository, watchStatusStore: ownerStore);
      await first.refresh();
      expect(first.watchMenuConnection, HabitWatchConnection.connected);
      first.dispose();

      repository.library = const HabitLibrary(
        watchConnection: HabitWatchConnection.checking,
      );
      final restored = HabitController(
        repository,
        watchStatusStore: ownerStore,
      );
      addTearDown(restored.dispose);
      await restored.refresh();
      expect(restored.watchMenuConnection, HabitWatchConnection.connected);

      final other = HabitController(
        repository,
        watchStatusStore: const HabitWatchStatusStore('owner-b'),
      );
      addTearDown(other.dispose);
      await other.refresh();
      expect(other.watchMenuConnection, isNull);
    },
  );

  testWidgets(
    'picker keeps same names separate and selects all numbers of a match',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previews = HabitRenderPreview();
      await previews.loadFonts(tester);
      HabitContact? selected;
      await tester.pumpWidget(
        RepaintBoundary(
          key: previews.key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: previews.enabled ? 'HabitAuditText' : null,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    selected = await pickHabitContact(
                      context,
                      existing: const [
                        HabitContact('周岚', '19900001031'),
                        HabitContact('周岚', '19900001032'),
                      ],
                      loadBook: () async => DeviceContactsSnapshot(
                        ContactAccess.authorized,
                        const [
                          DeviceContactRow(
                            name: '周岚',
                            phone: '19900001001',
                            contactId: 'one',
                          ),
                          DeviceContactRow(
                            name: '周岚',
                            phone: '19900001011',
                            contactId: 'one',
                          ),
                          DeviceContactRow(
                            name: '周岚',
                            phone: '19900001021',
                            contactId: 'two',
                          ),
                          DeviceContactRow(name: '周岚', phone: '19900001041'),
                        ],
                      ),
                    );
                  },
                  child: const Text('打开联系人选择'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开联系人选择'));
      await tester.pumpAndSettle();
      expect(find.text('周岚'), findsNWidgets(2));
      expect(find.text('19900001031 / 19900001032'), findsNothing);

      await tester.tap(find.text('通讯录'));
      await tester.pumpAndSettle();
      expect(find.text('周岚'), findsNWidgets(3));
      expect(find.text('19900001001 / 19900001011'), findsOneWidget);
      expect(find.text('19900001021'), findsOneWidget);
      await previews.capture(tester, '1885-contact-identities');
      await tester.enterText(find.byType(TextField), '19900001011');
      await tester.pumpAndSettle();
      expect(find.text('周岚'), findsOneWidget);
      await tester.tap(find.text('19900001001 / 19900001011'));
      await tester.pumpAndSettle();
      expect(find.text('选择通话号码'), findsOneWidget);
      expect(find.text('周岚有多个号码，请选这次通话使用的号码。'), findsOneWidget);
      expect(find.text('19900001001'), findsOneWidget);
      expect(find.text('19900001011'), findsOneWidget);
      await previews.capture(tester, '1885-contact-number-choice');
      await tester.tap(find.text('19900001001'));
      await tester.pumpAndSettle();
      expect(selected?.phone, '19900001001');

      await tester.tap(find.text('打开联系人选择'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('通讯录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('19900001001 / 19900001011'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(find.text('选择联系人'), findsNothing);
      expect(selected, isNull);
    },
  );

  test('fixed windows preserve a short tail and create no empty fragment', () {
    expect(sample.clips.map((clip) => (clip.startMs, clip.endMs)), [
      (0, 10000),
      (10000, 20000),
      (20000, 23001),
    ]);
    final exact = HabitRecording.fromMap({
      ...sample.toMap(),
      'durationMs': 20000,
    });
    expect(exact.clips.length, 2);
    expect(exact.clips.last.endMs, 20000);
  });

  test('simulated transcript ranges stay inside full and short clips', () {
    const mock = MockHabitLearning();
    for (final clip in [
      sample.clips[1],
      sample.clips.last,
      const HabitClip('tiny', 20000, 20001),
      const HabitClip('two-milliseconds', 20000, 20002),
    ]) {
      final lines = mock.dialogue(clip);
      expect(lines.first.range.startMs, clip.startMs);
      expect(lines.last.range.endMs, clip.endMs);
      expect(
        lines.every((line) => line.range.startMs < line.range.endMs),
        isTrue,
      );
      for (var i = 1; i < lines.length; i++) {
        expect(lines[i - 1].range.endMs, lines[i].range.startMs);
      }
    }
    expect(
      HabitAssociation.fromMap({'name': '测试联系人', 'phone': '19900001002'})
          .speaker,
      HabitSpeaker.a,
    );
    const corrected = HabitAssociation(
      contact: HabitContact('测试联系人', '19900001002'),
      speaker: HabitSpeaker.b,
    );
    expect(HabitAssociation.fromMap(corrected.toMap()).speaker, HabitSpeaker.b);
    expect(
      mock.transcript(const HabitClip('tiny', 20000, 20001), HabitSpeaker.a),
      isNotEmpty,
    );
  });

  test('editing a number cannot overwrite another learned contact', () async {
    const first = HabitContact('李工', '19900001002');
    const second = HabitContact('王总', '19900001003');
    final repository = _LibraryRepository(sample, includeLearnedSample: false);
    final original = HabitLibrary(
      recordings: [sample],
      associations: {
        sample.clips[0].id: const HabitAssociation(contact: first),
        sample.clips[1].id: const HabitAssociation(contact: second),
      },
      toneEdits: const {
        '19900001003': [HabitToneTag('直接', '确认时')],
      },
    );
    repository.library = original;
    final controller = HabitController(repository);
    addTearDown(controller.dispose);
    expect(
      await controller.edit(first, second, [], []),
      HabitProfileSave.duplicateNumber,
    );
    expect(repository.library, same(original));
  });

  testWidgets('habit state reads old profiles and round trips tone edits', (
    tester,
  ) async {
    const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var persisted = jsonEncode({
      'edits': {
        '19900001002': ['同事'],
      },
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'saveState') {
        persisted = call.arguments['state'] as String;
      }
      if (call.method == 'load') return {'state': persisted};
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const repository = IosHabitRepository('fixture-owner');
    final older = await repository.load();
    expect(older.edits['19900001002'], ['同事']);
    expect(older.toneEdits, isEmpty);
    await repository.save(
      older.copyWith(
        toneEdits: const {
          '19900001002': [HabitToneTag('直接', '迅速确认时间')],
          '19900001003': [],
        },
      ),
    );
    final reloaded = await repository.load();
    expect(reloaded.edits['19900001002'], ['同事']);
    final tag = reloaded.toneEdits['19900001002']!.single;
    expect((tag.name, tag.description), ('直接', '迅速确认时间'));
    expect(reloaded.toneEdits['19900001003'], isEmpty);
  });

  testWidgets(
    'manual sync shows button progress and ignores an old result on reopening',
    (tester) async {
      const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Map<String, Object?>? progress = {
        'phase': 'complete',
        'received': 2,
        'total': 2,
        'id': 'previous',
      };
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'sync') {
          progress = {'phase': 'connecting', 'received': 0, 'id': 'current'};
          return {'status': 'requested', 'batchId': 'current'};
        }
        if (call.method == 'load') {
          return {
            'recordings': [],
            'watchConnected': true,
            'watchSync': progress,
          };
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const arrivals = MethodChannel(
        'com.chaken.phoneagent/watch-recordings/arrivals',
      );
      messenger.setMockMethodCallHandler(arrivals, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(arrivals, null));
      final container = ProviderContainer(
        overrides: [
          habitOwnerProvider.overrideWithValue('fixture-owner'),
          habitOwnerBindingProvider.overrideWith((ref) async {}),
          habitRepositoryProvider.overrideWithValue(
            const IosHabitRepository('fixture-owner'),
          ),
        ],
      );
      addTearDown(container.dispose);

      Future<void> open() async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: HabitHomePage()),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> report(String phase, int received) async {
        progress = {
          'phase': phase,
          'received': received,
          'total': 3,
          'id': 'current',
          'foregroundTransfer': phase == 'transferring',
        };
        await container.read(habitControllerProvider.notifier).refresh();
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.text('已同步 2 条录音'), findsNothing);
      await tester.tap(find.text('同步录音'));
      await tester.pumpAndSettle();
      expect(find.text('等待手表响应'), findsNothing);
      expect(find.text('正在同步…'), findsOneWidget);
      expect(find.text('已同步 2 条录音'), findsNothing);
      await report('transferring', 1);
      expect(find.text('正在同步，已接收 1/3 条录音'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('正在同步，已接收 1/3 条录音'), findsOneWidget);
      await report('waiting', 1);
      expect(find.text('同步录音'), findsOneWidget);
      expect(find.text('等待手表响应'), findsNothing);
      await report('failed', 1);
      expect(find.text('同步失败，请重试'), findsOneWidget);
      expect(find.text('没有新录音'), findsNothing);
      await report('complete', 3);
      expect(find.text('已同步 3 条录音'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('已同步 3 条录音'), findsNothing);
      await report('complete', 3);
      expect(find.text('已同步 3 条录音'), findsNothing);

      progress = {
        'phase': 'complete',
        'received': 3,
        'total': 3,
        'id': 'expired-batch',
        'updatedAtMs': 0,
      };
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await container.read(habitControllerProvider.notifier).refresh();
      await open();
      expect(find.text('已同步 3 条录音'), findsNothing);
    },
  );

  testWidgets(
    'Watch menu reports connection and shares the home sync session',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final preview = HabitRenderPreview();
      await preview.loadFonts(tester);
      const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var connection = 'checking';
      var failLoad = false;
      var syncCount = 0;
      Map<String, Object?>? progress;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'load') {
          if (failLoad) throw PlatformException(code: 'watch_recording');
          return {'watchConnection': connection, 'watchSync': progress};
        }
        if (call.method == 'sync') {
          syncCount++;
          final batch = 'batch-$syncCount';
          progress = {'phase': 'connecting', 'received': 0, 'id': batch};
          return {'status': 'requested', 'batchId': batch};
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const arrivals = MethodChannel(
        'com.chaken.phoneagent/watch-recordings/arrivals',
      );
      messenger.setMockMethodCallHandler(arrivals, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(arrivals, null));
      final container = ProviderContainer(
        overrides: [
          habitOwnerProvider.overrideWithValue('fixture-owner'),
          habitOwnerBindingProvider.overrideWith((ref) async {}),
          habitRepositoryProvider.overrideWithValue(
            const IosHabitRepository('fixture-owner'),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: preview.key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                fontFamily: preview.enabled ? 'HabitAuditText' : null,
              ),
              builder: (_, child) => DouLayoutScope(
                data: const DouLayoutData(enabled: true, outerDisplay: true),
                child: child!,
              ),
              home: const HabitHomePage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final menu = tester.widget<PopupMenuButton>(
        find.byWidgetPredicate((widget) => widget is PopupMenuButton),
      );
      expect(menu.color, Colors.white);
      expect(menu.surfaceTintColor, Colors.transparent);
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      final watch = find.text('Apple Watch');
      expect(watch, findsOneWidget);
      expect(find.text('未配对'), findsNothing);
      expect(find.text('未安装'), findsNothing);
      expect(find.text('已安装'), findsNothing);

      Future<void> refreshWatch(String status) async {
        connection = status;
        await container.read(habitControllerProvider.notifier).refresh();
        await tester.pumpAndSettle();
      }

      await refreshWatch('unpaired');
      expect(find.text('未配对'), findsOneWidget);
      await refreshWatch('missingApp');
      expect(find.text('未配对'), findsNothing);
      expect(find.text('未安装'), findsOneWidget);
      await preview.capture(tester, 'v25-watch-menu-not-installed');
      await tester.tap(watch);
      await tester.pumpAndSettle();
      Finder inSheet(Finder target) =>
          find.descendant(of: find.byType(BottomSheet), matching: target);

      expect(inSheet(find.text('查看安装方法')), findsOneWidget);
      expect(inSheet(find.text('同步录音')), findsNothing);
      await tester.tap(inSheet(find.text('查看安装方法')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(inSheet(find.text('查看安装方法')), findsNothing);
      expect(inSheet(find.textContaining('「可用 App」')), findsOneWidget);
      await preview.capture(tester, 'v25-watch-install-guide');
      await tester.tap(inSheet(find.text('完成')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Apple Watch 已断开'), findsOneWidget);
      final installHint = find.text('• 请先在 Apple Watch 上安装 PhoneAgent。');
      final connectionHint = find.text(
        '• 将 Apple Watch 靠近 iPhone，并打开手表上的 PhoneAgent。',
      );
      expect(installHint, findsOneWidget);
      expect(connectionHint, findsNothing);

      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apple Watch'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('查看安装方法')), findsOneWidget);
      expect(inSheet(find.textContaining('「可用 App」')), findsNothing);

      connection = 'disconnected';
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(inSheet(find.textContaining('暂未连接')), findsOneWidget);
      await preview.capture(tester, 'v25-watch-details-disconnected');
      await tester.tap(inSheet(find.text('同步录音')));
      await tester.pumpAndSettle();
      expect(syncCount, 1);
      final wakeWatch = find.text('请轻晃手腕，唤醒 Apple Watch 以同步录音');
      expect(wakeWatch, findsOneWidget);
      expect(inSheet(find.text('正在同步…')), findsOneWidget);
      final syncButton = tester.widget<HabitButton>(
        inSheet(find.widgetWithText(HabitButton, '正在同步…')),
      );
      expect(syncButton.onPressed, isNull);

      await tester.pump(const Duration(seconds: 2));
      expect(inSheet(find.text('正在同步…')), findsOneWidget);
      expect(wakeWatch, findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(inSheet(find.text('同步录音')), findsOneWidget);
      progress = {
        'phase': 'waiting',
        'received': 0,
        'id': 'batch-1',
        'responseTimedOut': true,
      };
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(inSheet(find.textContaining('暂未连接')), findsOneWidget);
      expect(find.text('没有新录音'), findsNothing);
      expect(inSheet(find.textContaining('每 10 分钟')), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(wakeWatch, findsNothing);

      progress = {
        'phase': 'transferring',
        'received': 0,
        'total': 1,
        'id': 'batch-1',
        'foregroundTransfer': false,
      };
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(inSheet(find.text('同步录音')), findsOneWidget);
      expect(inSheet(find.textContaining('已接收')), findsNothing);

      progress = {'phase': 'empty', 'received': 0, 'id': 'batch-1'};
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.text('没有新录音'), findsNothing);
      expect(inSheet(find.textContaining('每 10 分钟')), findsNothing);

      progress = {'phase': 'empty', 'received': 0, 'total': 0, 'id': 'batch-1'};
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(inSheet(find.textContaining('暂未连接')), findsOneWidget);
      expect(find.text('没有新录音'), findsNothing);
      connection = 'connected';
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(inSheet(find.textContaining('已安装')), findsOneWidget);
      expect(find.text('没有新录音'), findsNothing);

      await tester.tap(inSheet(find.text('同步录音')));
      await tester.pumpAndSettle();
      expect(syncCount, 2);
      progress = {
        'phase': 'empty',
        'received': 0,
        'total': 0,
        'id': 'batch-1',
        'emptyNoticeEligible': true,
      };
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.text('没有新录音'), findsNothing);

      progress = {...progress!, 'id': 'batch-2'};
      await container.read(habitControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.text('等待手表响应'), findsNothing);
      expect(find.text('没有新录音'), findsOneWidget);
      expect(find.byKey(const ValueKey('nativeNoticeSurface')), findsOneWidget);
      expect(inSheet(find.textContaining('每 10 分钟')), findsOneWidget);
      final toast = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('nativeNoticeSurface')),
      );
      expect((toast.decoration as BoxDecoration).color, Colors.black);
      final toastRect = tester.getRect(
        find.byKey(const ValueKey('nativeNoticeSurface')),
      );
      final buttonRect = tester.getRect(
        inSheet(find.widgetWithText(HabitButton, '同步录音')),
      );
      expect(buttonRect.top - toastRect.bottom, closeTo(12, 1));
      expect(toastRect.center.dx, closeTo(buttonRect.center.dx, 1));
      await preview.capture(tester, 'v25-watch-no-new');
      await tester.tap(inSheet(find.text('完成')));
      await tester.pumpAndSettle();
      expect(find.text('没有新录音'), findsNothing);
      expect(find.textContaining('每 10 分钟'), findsOneWidget);
      expect(find.text('Apple Watch 已断开'), findsNothing);
      await refreshWatch('disconnected');
      expect(find.text('Apple Watch 已断开'), findsNothing);
      expect(installHint, findsNothing);
      expect(connectionHint, findsNothing);
      expect(find.textContaining('每 10 分钟'), findsNothing);
      progress = {...progress!, 'emptyNoticeEligible': false};
      await refreshWatch('connected');
      expect(find.text('Apple Watch 已断开'), findsNothing);
      expect(installHint, findsNothing);
      expect(connectionHint, findsNothing);
      expect(find.textContaining('每 10 分钟'), findsNothing);
      expect(find.text('没有新录音'), findsNothing);
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      expect(find.text('已安装'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Apple Watch.*已连接')), findsNothing);
      await preview.capture(tester, 'v25-watch-menu-installed');

      await refreshWatch('checking');
      expect(find.text('已安装'), findsOneWidget);
      failLoad = true;
      await refreshWatch('checking');
      expect(find.text('已安装'), findsOneWidget);
      failLoad = false;
      await refreshWatch('unavailable');
      expect(find.text('已安装'), findsNothing);
      expect(find.text('未安装'), findsNothing);
    },
  );

  testWidgets(
    'sync, select a clip, associate, skip, restore and change the same clip',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final preview = HabitRenderPreview();
      final repository = _LibraryRepository(
        sample,
        includeLearnedSample: preview.enabled,
      );
      await preview.loadFonts(tester);
      final playbackRequests = <MethodCall>[];
      final toneRequests = <MethodCall>[];
      const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'preparePlayback') playbackRequests.add(call);
        if (call.method == 'previewTone') toneRequests.add(call);
        if (call.method == 'playback') {
          return {'playing': false, 'positionMs': 0};
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            habitOwnerProvider.overrideWithValue('fixture-owner'),
            habitOwnerBindingProvider.overrideWith((ref) async {}),
            habitRepositoryProvider.overrideWithValue(repository),
            deviceContactSourceProvider.overrideWithValue(_AddressBook()),
          ],
          child: RepaintBoundary(
            key: preview.key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                platform: TargetPlatform.iOS,
                fontFamily: preview.enabled ? 'HabitAuditText' : null,
              ),
              home: const HabitHomePage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      const disconnectedNotice = 'Apple Watch 已断开';
      expect(find.text(disconnectedNotice), findsNothing);
      await preview.capture(tester, 'home-empty');
      repository.syncResult = HabitWatchSync.disconnected;
      await tester.tap(find.text('同步录音'));
      await tester.pumpAndSettle();
      expect(find.text(disconnectedNotice), findsNothing);
      expect(find.text('请轻晃手腕，唤醒 Apple Watch 以同步录音'), findsOneWidget);
      expect(find.text('手表未连接，连接后会自动同步'), findsNothing);
      await preview.capture(tester, 'home-disconnected');

      repository.syncResult = HabitWatchSync.empty;
      await tester.tap(find.text('同步录音'));
      await tester.pumpAndSettle();
      expect(find.text('没有新录音'), findsOneWidget);
      expect(find.text(disconnectedNotice), findsNothing);
      expect(find.textContaining('每 10 分钟'), findsOneWidget);
      await preview.capture(tester, 'home-no-new');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('没有新录音'), findsNothing);

      repository.syncResult = HabitWatchSync.requested;
      await tester.tap(find.text('同步录音'));
      await tester.pumpAndSettle();
      expect(repository.syncCount, 3);
      expect(find.text('已同步 ${preview.enabled ? 2 : 1} 条录音'), findsOneWidget);
      await preview.capture(tester, 'home-synced');
      await tester.tap(find.text('录音待关联'));
      await tester.pumpAndSettle();
      await preview.capture(tester, 'pending');
      await tester.tap(find.textContaining(sample.name));
      await tester.pumpAndSettle();
      await preview.capture(tester, 'details');
      if (preview.enabled) {
        await tester.tap(find.text('关联已有联系人'));
        await tester.pumpAndSettle();
        await preview.capture(tester, 'picker');
        await tester.tap(find.byTooltip('关闭'));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.bySemanticsLabel('试听片段 2'));
      await tester.pumpAndSettle();
      expect(find.text('片段 2'), findsOneWidget);
      expect(playbackRequests.single.arguments, containsPair('start', 10000));
      expect(playbackRequests.single.arguments, containsPair('end', 20000));
      await tester.tap(find.text('手动填写联系人信息'));
      await tester.pumpAndSettle();
      await preview.capture(tester, 'manual');
      await _typeContact(tester, '王总', '19900001001');
      expect(
        repository.library.clipsFor('19900001001').single.clip.id,
        sample.clips[1].id,
      );
      expect(find.text('已学习 · 模拟转写'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('试听片段 3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('跳过'));
      await tester.pumpAndSettle();
      expect(
        repository.library.association(sample.clips[2]).status,
        HabitClipStatus.skipped,
      );
      await tester.tap(find.text('恢复片段'));
      await tester.pumpAndSettle();
      expect(
        repository.library.association(sample.clips[2]).status,
        HabitClipStatus.pending,
      );

      await tester.tap(find.bySemanticsLabel('试听片段 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('更改联系人'));
      await tester.pumpAndSettle();
      expect(find.text('选择联系人'), findsOneWidget);
      await tester.tap(find.text('通讯录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('李工'));
      await tester.pumpAndSettle();
      expect(repository.library.clipsFor('19900001001'), isEmpty);
      expect(
        repository.library.clipsFor('19900001002').single.clip.id,
        sample.clips[1].id,
      );
      expect(
        repository.library.association(sample.clips.first).status,
        HabitClipStatus.pending,
      );

      await tester.tap(find.text('查看完整录音'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('播放完整录音'));
      await tester.pumpAndSettle();
      expect(playbackRequests.last.arguments, containsPair('start', 0));
      expect(playbackRequests.last.arguments, containsPair('end', 23001));

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('李工'));
      await tester.pumpAndSettle();
      await preview.capture(tester, 'profile');
      expect(find.text('模拟语气分布'), findsOneWidget);
      final previewAction = find.text('试听');
      if (previewAction.hitTestable().evaluate().isEmpty) {
        await tester.ensureVisible(previewAction);
      }
      await tester.tap(previewAction);
      if (preview.enabled) {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await preview.capture(tester, 'tone-generating');
      }
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await preview.capture(tester, 'tone');
      await tester.tap(find.text('播放试听'));
      await tester.pumpAndSettle();
      expect(toneRequests.single.arguments, containsPair('tone', 0));
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();

      final correctSpeaker = find.text('更正说话人');
      await tester.scrollUntilVisible(
        correctSpeaker,
        300,
        scrollable: find.descendant(
          of: find.byType(HabitProfilePage),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        ),
      );
      await preview.capture(tester, 'profile-history');
      await tester.tap(correctSpeaker);
      await tester.pumpAndSettle();
      expect(find.text('录音转写'), findsOneWidget);
      expect(find.text('当前是我'), findsOneWidget);
      await preview.capture(tester, 'speaker-correction');

      await tester.tap(find.byTooltip('试听说话人 B'));
      await tester.pumpAndSettle();
      expect(playbackRequests.last.arguments, containsPair('start', 14500));
      expect(playbackRequests.last.arguments, containsPair('end', 16800));
      await tester.tap(find.bySemanticsLabel('试听时间线第 3 句'));
      await tester.pumpAndSettle();
      expect(playbackRequests.last.arguments, containsPair('start', 16800));
      expect(playbackRequests.last.arguments, containsPair('end', 20000));

      await tester.tap(find.text('查看完整对话'));
      await tester.pumpAndSettle();
      expect(find.text('逐句转写 · 模拟结果'), findsOneWidget);
      await tester.tap(find.text('收起完整对话'));
      await tester.pumpAndSettle();
      expect(find.text('逐句转写 · 模拟结果'), findsNothing);
      await tester.tap(find.text('是我'));
      await tester.pumpAndSettle();
      expect(
        repository.library.association(sample.clips[1]).speaker,
        HabitSpeaker.b,
      );
      expect(
        repository.library.association(sample.clips[1]).contact?.phone,
        '19900001002',
      );
      expect(
        repository.library.association(sample.clips[0]).status,
        HabitClipStatus.pending,
      );
      await preview.capture(tester, 'transcript');
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('编辑'));
      await tester.pumpAndSettle();
      await preview.capture(tester, 'profile-edit');
      await tester.enterText(find.byKey(const ValueKey('称呼')), '取消的称呼');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repository.library.clipsFor('19900001002').length, 1);
      expect(
        repository.library.learnedContacts.any((c) => c.name == '取消的称呼'),
        isFalse,
      );

      await tester.tap(find.byTooltip('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('电话号码')),
        '199 0000 1004',
      );
      await tester.enterText(find.byKey(const ValueKey('称呼')), '李经理');
      await tester.enterText(find.byKey(const ValueKey('关系')), '同事');
      final addTone = find.text('加一个语气');
      await tester.scrollUntilVisible(
        addTone,
        270,
        scrollable: find.byType(Scrollable).first,
      );
      await preview.capture(tester, 'profile-edit-tones');
      final removeTag = find.byTooltip('删除语气标签').last;
      await tester.ensureVisible(removeTag);
      await tester.tap(removeTag);
      await tester.pumpAndSettle();
      await tester.ensureVisible(addTone);
      await tester.tap(addTone);
      await tester.pumpAndSettle();
      await tester.ensureVisible(addTone);
      final toneFields = find.byType(TextFormField);
      await tester.enterText(
        toneFields.at(toneFields.evaluate().length - 2),
        '直接',
      );
      await tester.enterText(toneFields.last, '迅速确认时间');
      final previewDraft = find.text('按这几个试听');
      await tester.ensureVisible(previewDraft);
      await tester.tap(previewDraft);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, '直接'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '轻快、开心'), findsNothing);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(repository.library.toneEdits, isEmpty);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(repository.library.clipsFor('19900001002'), isEmpty);
      expect(
        repository.library.clipsFor('19900001004').single.clip.id,
        sample.clips[1].id,
      );
      expect(
        repository.library.association(sample.clips[1]).speaker,
        HabitSpeaker.b,
      );
      expect(repository.library.edits['19900001004']!.first, '同事');
      expect(repository.library.toneEdits['19900001004']!.last.name, '直接');
      expect(
        repository.library.toneEdits['19900001004']!.last.description,
        '迅速确认时间',
      );
      expect(find.text('李经理'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

class _AddressBook implements DeviceContactSource {
  @override
  Future<DeviceContactsSnapshot> load({bool requestPermission = false}) async =>
      DeviceContactsSnapshot(ContactAccess.authorized, [
        const DeviceContactRow(name: '李工', phone: '19900001002'),
      ]);
}

Future<void> _typeContact(
  WidgetTester tester,
  String name,
  String phone,
) async {
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), name);
  await tester.enterText(fields.at(1), phone);
  await tester.tap(find.text('保存并关联'));
  await tester.pumpAndSettle();
}

class _LibraryRepository implements HabitRepository {
  _LibraryRepository(this.sample, {required this.includeLearnedSample});

  final HabitRecording sample;
  final bool includeLearnedSample;
  HabitLibrary library = const HabitLibrary();
  int syncCount = 0;
  HabitWatchSync syncResult = HabitWatchSync.requested;

  @override
  Future<HabitLibrary> load() async => library;

  @override
  Future<HabitWatchSyncReceipt> requestWatchSync() async {
    syncCount++;
    final batchId = 'batch-$syncCount';
    if (syncResult == HabitWatchSync.empty) {
      library = HabitLibrary(
        watchConnection: HabitWatchConnection.connected,
        watchSync: HabitWatchSyncProgress(
          HabitWatchSyncPhase.empty,
          0,
          0,
          id: batchId,
          emptyNoticeEligible: true,
        ),
      );
      return (status: HabitWatchSync.requested, batchId: batchId);
    }
    if (syncResult != HabitWatchSync.requested) {
      return (status: syncResult, batchId: batchId);
    }
    if (includeLearnedSample) {
      final learned = HabitRecording.fromMap({
        ...sample.toMap(),
        'id': 'learned-sample',
        'name': 'Archive_sample.m4a',
        'durationMs': 9000,
      });
      library = library.copyWith(
        recordings: [sample, learned],
        associations: {
          learned.clips.single.id: const HabitAssociation(
            contact: HabitContact('陈悦', '19900001003'),
          ),
        },
      );
    } else {
      library = library.copyWith(recordings: [sample]);
    }
    library = HabitLibrary(
      recordings: library.recordings,
      associations: library.associations,
      watchSync: HabitWatchSyncProgress(
        HabitWatchSyncPhase.complete,
        library.recordings.length,
        library.recordings.length,
        id: batchId,
      ),
    );
    return (status: syncResult, batchId: batchId);
  }

  @override
  Future<void> save(HabitLibrary library) async => this.library = library;

  @override
  Stream<void> get watchArrivals => const Stream.empty();
}
