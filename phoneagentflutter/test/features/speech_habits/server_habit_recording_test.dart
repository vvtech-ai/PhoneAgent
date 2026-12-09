import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/design/dou/dou_action_surface.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/app/business_providers.dart'
    show accountApiProvider, loginEpochProvider;
import 'package:phone_agent/app/certified_recording_providers.dart';
import 'package:phone_agent/core/network/account_api.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/core/network/service_routes.dart';
import 'package:phone_agent/core/network/signing/c1_credentials.dart';
import 'package:phone_agent/core/network/signing/c1_transport.dart';
import 'package:phone_agent/features/speech_habits/data/api_habit_recordings.dart';
import 'package:phone_agent/features/speech_habits/data/ios_habit_repository.dart';
import 'package:phone_agent/features/speech_habits/data/server_habit_repository.dart';
import 'package:phone_agent/features/speech_habits/domain/habit_recording.dart';
import 'package:phone_agent/features/speech_habits/domain/habit_library.dart';
import 'package:phone_agent/features/speech_habits/domain/habit_storage.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_providers.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_home_page.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_entry_page.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_pending_page.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_profile_page.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_profile_recording_page.dart';
import 'package:phone_agent/features/speech_habits/presentation/pages/habit_recording_page.dart';
import 'package:phone_agent/features/speech_habits/presentation/widgets/habit_surface.dart';
import 'package:phone_agent/features/voice_clone/data/certified_recording_codec.dart';
import 'package:phone_agent/features/voice_clone/data/certified_recording_repository.dart';
import 'package:phone_agent/features/voice_clone/domain/certified_recording_store.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';

import 'habit_render_preview.dart';

part 'habit_storage_cases.dart';
part 'habit_profile_cases.dart';
part 'habit_new_contract_cases.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _testHabitStorage();
  _testHabitProfile();
  _testNewHabitContract();

  for (final edge in [null, DouBarEdge.leading, DouBarEdge.trailing]) {
    testWidgets(
      'recording detail places its back button at ${edge ?? 'AppBar'}',
      (tester) async {
        tester.view.physicalSize = const Size(466, 678);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final recording =
            HabitRecording(
              id: 'dou-recording',
              name: 'Watch_dou.m4a',
              path: 'fixture.m4a',
              startedAt: DateTime.utc(2026, 11, 28),
              durationMs: 10000,
              source: 'Apple Watch',
            ).withScreening(HabitRecordingStatus.ready, [
              const HabitClip('sdk:93', 500, 4300, serverId: 93),
            ]);
        final repository = _ScreenFixture(recording)
          ..associations = {'sdk:93': const HabitAssociation(skipped: true)};
        addTearDown(repository.arrivals.close);
        final occlusion = Rect.fromLTWH(
          edge == DouBarEdge.leading ? 0 : 394,
          70,
          72,
          75,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              habitOwnerProvider.overrideWithValue('fixture'),
              habitOwnerBindingProvider.overrideWith((ref) async {}),
              habitRepositoryProvider.overrideWithValue(repository),
            ],
            child: MaterialApp(
              theme: ThemeData(platform: TargetPlatform.iOS),
              builder: (context, child) => DouLayoutScope(
                data: edge == null
                    ? const DouLayoutData()
                    : DouLayoutData(
                        enabled: true,
                        innerDisplay: true,
                        barEdge: edge,
                        regions: [
                          DouReservedRegion(
                            id: 'scene-status-bar',
                            kind: DouRegionKind.occlusion,
                            rect: occlusion,
                          ),
                        ],
                      ),
                child: child!,
              ),
              home: const HabitPendingPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(recording.name));
        await tester.pumpAndSettle();
        final back = find.byTooltip('返回');
        final rail = find.byType(DouRailBackButton);
        expect(back, findsOneWidget);
        expect(find.text('已跳过'), findsOneWidget);
        final play = tester.widget<IconButton>(
          find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == '试听所选片段',
          ),
        );
        if (edge != null) {
          expect(play.icon, isA<HabitPlayGlyph>());
          expect(play.style?.shape?.resolve({}), isA<CircleBorder>());
          expect(
            play.style?.backgroundColor?.resolve({}),
            const Color(0xffe7f2ff),
          );
        } else {
          expect((play.icon as Icon).icon, Icons.play_arrow);
        }
        if (edge != null) {
          expect(rail, findsOneWidget);
          final rect = tester.getRect(back);
          expect(rect.top, greaterThanOrEqualTo(occlusion.bottom));
          if (edge == DouBarEdge.leading) {
            expect(rect.right, lessThanOrEqualTo(72));
          } else {
            expect(rect.left, greaterThanOrEqualTo(394));
          }
        } else {
          expect(rail, findsNothing);
          expect(
            find.descendant(of: find.byType(AppBar), matching: back),
            findsOneWidget,
          );
        }
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.text('待关联录音'), findsOneWidget);
      },
    );
  }

  for (final dropUploadResponse in [false, true]) {
    final uploadFailure = dropUploadResponse ? 'lost upload response' : '503';
    test(
      '429 and $uploadFailure recover one source without replaying accepted writes',
      () async {
        const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final folder = await Directory.systemTemp.createTemp('habits-1885-');
        addTearDown(() => folder.delete(recursive: true));
        final original = await File('${folder.path}/fixture.m4a')
            .writeAsBytes([1, 2, 3]);
        final digest = sha256.convert([1, 2, 3]).toString();
        const start = 1795500000000;
        final window = {'startMs': 10000, 'endMs': 15000};
        var persisted = '{}';
        var localPresent = true;
        messenger.setMockMethodCallHandler(channel, (call) async {
          return switch (call.method) {
            'load' => {
              'recordings': [
                if (localPresent)
                  {
                    'id': 'fixture',
                    'name': 'fixture.m4a',
                    'path': original.path,
                    'startedAtMs': start,
                    'durationMs': 22000,
                    'source': 'Apple Watch',
                  },
              ],
            },
            'screeningState' => persisted,
            'saveScreeningState' =>
              persisted = call.arguments['state'] as String,
            'callWindows' => [window],
            _ => throw UnimplementedError(call.method),
          };
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        final wave = Uint8List.fromList([
          ...ascii.encode('RIFF'),
          36,
          0,
          0,
          0,
          ...ascii.encode('WAVEfmt '),
          16,
          0,
          0,
          0,
          1,
          0,
          1,
          0,
          128,
          62,
          0,
          0,
          0,
          125,
          0,
          0,
          2,
          0,
          16,
          0,
          ...ascii.encode('data'),
          0,
          0,
          0,
          0,
        ]);
        final certified = CertifiedCloneRecording(
          audio: wave,
          audioSha256: sha256.convert(wave).toString(),
          personFingerprint: 'fixture-person',
          scriptVersion: '1',
          receipt: 'fixture-receipt',
        );
        final blobs = _Blobs(null);
        final repository = CertifiedRecordingRepository(
          binding: 'fixture',
          blobs: blobs,
          downloads: _Download(),
          isCurrent: () => true,
        );
        addTearDown(repository.close);
        final adapter = _Adapter({
          'id': 91,
          'sha256': digest,
          'recordedAtMs': start,
          'durationMs': 22000,
          'status': 'ready',
          'recommendationsReady': true,
          'callWindows': [window],
          'parts': [
            {
              'id': 93,
              'startMs': 500,
              'endMs': 4300,
              'kind': 'UNMATCHED',
              'voice': 'OWNER',
              'linkable': true,
              'version': 0,
              'status': 'unassigned',
            },
          ],
        }, dropUploadResponse: dropUploadResponse);
        adapter.restoredRecording = certified;
        final account = AccountApi(
          AppConfig.parse(
            environment: 'dev',
            apiBaseUrl: 'https://agent.example.test/aiassistant-api/',
            sdkApiBaseUrl: 'https://sdk.example.test/aiassistant-sdk-api/',
          ),
          _Session(),
          client: Dio()..httpClientAdapter = adapter,
          signing: C1Transport(_Signing()),
        );
        addTearDown(account.close);
        ServerHabitRepository open() => ServerHabitRepository(
          const IosHabitRepository('fixture'),
          ApiHabitRecordings(account),
          repository,
        );
        final first = open();
        if (dropUploadResponse) {
          adapter.cloneReady = false;
          adapter.referenceAvailable = false;
        }
        await first.advance(poll: false, publish: () async {});
        expect(
          blobs.reads,
          1,
          reason: 'read local certification once per attempt',
        );
        expect(
          (await first.load()).recordings.single.status,
          HabitRecordingStatus.needsCertification,
        );
        expect(adapter.uploads, 0);
        expect(await original.exists(), isTrue);
        if (dropUploadResponse) {
          expect(
            adapter.requests.any((r) => r.uri.path.endsWith('/reference')),
            isTrue,
          );
          adapter.referenceAvailable = true;
          adapter.rotateReferenceOnDownload = true;
        } else {
          await blobs.replace(
            CertifiedRecordingCodec.encode('fixture', certified),
          );
          adapter.referenceCheckUnavailable = true;
        }

        await first.advance(poll: false, reconcile: true, publish: () async {});
        expect(
          (await first.load()).recordings.single.status,
          HabitRecordingStatus.failed,
        );
        expect(adapter.uploads, 1);
        expect(
          (await first.load()).recordings.single.screeningMessage,
          contains('稍后重试'),
        );
        expect(await original.exists(), isTrue);
        await first.advance(
          poll: true,
          retryRecordingId: 'fixture',
          publish: () async {},
        );
        expect(adapter.uploads, 2);
        final sourceRequests = adapter.requests
            .where((request) => request.uri.path.endsWith('/recording-sources'))
            .toList();
        final firstPost = sourceRequests.indexWhere((r) => r.method == 'POST');
        // A local original no longer needs a separate server-reference preflight.
        expect(firstPost, 2);
        expect(sourceRequests[firstPost - 1].method, 'GET');
        expect(sourceRequests[firstPost + 1].method, 'GET');
        expect(sourceRequests[firstPost + 1].uri.queryParameters, {
          'recordingSha256': digest,
          'allowMissing': 'true',
        });
        expect(adapter.referenceRegistrations, 0);
        expect(
          adapter.requests
              .where((r) => r.uri.path.endsWith('/download'))
              .map((r) => r.uri.pathSegments[r.uri.pathSegments.length - 2]),
          dropUploadResponse
              ? ['fixture-reference', 'replacement-reference']
              : [],
        );
        expect(adapter.uploadMetadata.toSet(), hasLength(1));
        expect(adapter.uploadRequestIds, everyElement(isA<String>()));
        expect(adapter.uploadRequestIds.toSet(), hasLength(2));
        expect(persisted, isNot(contains('fixture-receipt')));
        first.close();

        final restarted = open();
        addTearDown(restarted.close);
        await restarted.advance(poll: true, publish: () async {});
        final row = (await restarted.load()).recordings.single;
        expect(row.status, HabitRecordingStatus.ready);
        expect(row.clips.map((clip) => clip.canAssociate), [true, false]);
        expect(row.clips.map((clip) => (clip.startMs, clip.endMs)), [
          (500, 4300),
          (10000, 15000),
        ]);
        expect(adapter.uploads, 2);
        await expectLater(
          restarted.select(row.clips.last, const HabitAssociation()),
          throwsA(ApiFailure.rejected),
        );
        adapter.loseSelectionResponse = true;
        await expectLater(
          restarted.select(
            row.clips.first,
            const HabitAssociation(contact: HabitContact('测试', '13800000001')),
          ),
          throwsA(ApiFailure.network),
        );
        expect((adapter.source['parts'] as List).single['version'], 1);
        expect(
          (await restarted.load()).associations['sdk:93']?.contact,
          isNull,
        );
        await restarted.advance(
          poll: true,
          reconcile: true,
          publish: () async {},
        );
        expect(adapter.selections, 1);
        localPresent = false;
        final afterCleanup = await restarted.load();
        expect(afterCleanup.recordings.single.hasOriginal, isFalse);
        expect(afterCleanup.recordings.single.clips.single.id, 'sdk:93');
        expect(
          afterCleanup.associations['sdk:93']?.contact?.phone,
          '13800000001',
        );

        // A different client updated the selection since this page loaded.
        adapter.loseSelectionResponse = false;
        adapter.selectionConflict = true;
        final currentClip = afterCleanup.recordings.single.clips.single;
        await expectLater(
          restarted.select(currentClip, const HabitAssociation(skipped: true)),
          throwsA(
            isA<ApiHttpFailure>().having(
              (error) => error.statusCode,
              'status',
              409,
            ),
          ),
        );
        final afterConflict = await restarted.load();
        expect(afterConflict.recordings.single.clips.single.version, 2);
        expect(
          afterConflict.associations['sdk:93']?.contact?.phone,
          '13800000002',
        );
        expect(adapter.selections, 2);
      },
    );
  }
  testWidgets(
    'screening becomes the Demo timeline with a playback-only window',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final preview = HabitRenderPreview();
      await preview.loadFonts(tester);
      final recording = HabitRecording(
        id: 'details',
        name: 'Watch_sample.m4a',
        path: 'fixture.m4a',
        startedAt: DateTime.utc(2026, 11, 25, 6),
        durationMs: 22000,
        source: 'Apple Watch',
      );
      final repository = _ScreenFixture(
        recording.withScreening(HabitRecordingStatus.processing, []),
      );
      addTearDown(repository.arrivals.close);
      const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final playbackCalls = <MethodCall>[];
      var position = 0;
      var playing = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        playbackCalls.add(call);
        final arguments = call.arguments as Map<Object?, Object?>;
        if (call.method == 'preparePlayback') {
          playing = arguments['autoplay'] == true;
          position = 0;
          return null;
        }
        switch (arguments['op']) {
          case 'seek':
            position = arguments['offset'] as int;
          case 'toggle':
            playing = !playing;
          case 'release':
            playing = false;
        }
        return {'positionMs': position, 'playing': playing};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            habitOwnerProvider.overrideWithValue('fixture'),
            habitOwnerBindingProvider.overrideWith((ref) async {}),
            habitRepositoryProvider.overrideWithValue(repository),
          ],
          child: RepaintBoundary(
            key: preview.key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                platform: TargetPlatform.iOS,
                fontFamily: preview.enabled ? 'HabitAuditText' : null,
              ),
              home: const HabitPendingPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('正在筛选片段'), findsOneWidget);
      await preview.capture(tester, '1885-screening-list');
      await tester.tap(find.text('Watch_sample.m4a'));
      await tester.pumpAndSettle();
      expect(find.text('正在筛选片段'), findsOneWidget);
      await preview.capture(tester, '1885-screening-detail');

      repository.row = recording.withScreening(HabitRecordingStatus.ready, [
        const HabitClip('sdk:93', 500, 4300, serverId: 93, kind: 'CALL'),
        const HabitClip('sdk:94', 5000, 8800, serverId: 94),
        const HabitClip(
          'window:10000',
          10000,
          15000,
          kind: 'WINDOW',
          canAssociate: false,
        ),
      ]);
      repository.arrivals.add(null);
      await tester.pumpAndSettle();
      expect(find.text('正在筛选片段'), findsNothing);
      expect(find.text('关联已有联系人'), findsOneWidget);
      await preview.capture(tester, '1885-recommended-part');
      final slider = find.byType(Slider);
      await tester.tapAt(tester.getCenter(slider));
      await tester.pumpAndSettle();
      expect(playbackCalls.first.method, 'preparePlayback');
      expect(playbackCalls.first.arguments['autoplay'], isFalse);
      expect(position, greaterThan(0));
      expect(playing, isFalse);
      await tester.tap(find.bySemanticsLabel(RegExp('未找到对应通话.*试听片段 2')));
      await tester.pumpAndSettle();
      expect(playing, isTrue);
      expect(
        find.textContaining('未找到对应通话', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('关联已有联系人'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('通话时段.*试听片段 3')));
      await tester.pumpAndSettle();
      expect(find.text('关联已有联系人'), findsNothing);
      expect(find.text('手动填写联系人信息'), findsNothing);
      expect(find.text('跳过'), findsNothing);
      expect(find.text('仅供试听'), findsOneWidget);
      await preview.capture(tester, '1885-playback-only-part');

      repository.row = recording.withScreening(HabitRecordingStatus.ready, [
        const HabitClip('sdk:93', 500, 4300, serverId: 93, kind: 'CALL'),
      ], originalPath: '');
      repository.arrivals.add(null);
      await tester.pumpAndSettle();
      expect(find.text('本机原声已清理'), findsOneWidget);
      expect(find.text('查看完整录音'), findsNothing);
      expect(find.text('关联已有联系人'), findsOneWidget);
      await preview.capture(tester, '1885-original-removed');

      const contact = HabitContact('测试联系人', '13800000001');
      for (final (status, message) in [
        ('processing', '学习中，可以离开此页。'),
        ('ready', '已学习，已归入该联系人的说话习惯。'),
        ('failed', '学习失败，之前学到的说话习惯仍可使用。'),
      ]) {
        repository.row = recording.withScreening(HabitRecordingStatus.ready, [
          HabitClip('sdk:93', 500, 4300, serverId: 93, learningStatus: status),
        ]);
        repository.associations = {
          'sdk:93': const HabitAssociation(contact: contact),
        };
        repository.arrivals.add(null);
        await tester.pumpAndSettle();
        expect(find.text(contact.name), findsOneWidget);
        expect(
          find.text(message),
          status == 'ready' ? findsNothing : findsOneWidget,
        );
        expect(find.text('更改联系人'), findsOneWidget);
        expect(find.text('关联已有联系人'), findsNothing);
        expect(find.text('跳过'), findsNothing);
        expect(find.text('恢复片段'), findsNothing);
        if (status != 'ready') {
          expect(
            tester.getTopLeft(find.text('查看完整录音')).dy,
            lessThan(tester.getTopLeft(find.text(message)).dy),
          );
        }
        await preview.capture(tester, '1885-learning-$status');
      }

      await tester.tap(find.byTooltip('返回'));
      for (final (status, skipped, label) in [
        ('processing', false, '学习中'),
        ('failed', false, '已整理'),
        ('skipped', true, '已整理'),
      ]) {
        repository.row = recording.withScreening(HabitRecordingStatus.ready, [
          HabitClip('sdk:93', 500, 4300, serverId: 93, learningStatus: status),
        ]);
        repository.associations = {
          'sdk:93': skipped
              ? const HabitAssociation(skipped: true)
              : const HabitAssociation(contact: contact),
        };
        repository.arrivals.add(null);
        await tester.pumpAndSettle();
        expect(find.text(label), findsNWidgets(label == '已整理' ? 2 : 1));
        expect(find.text('已学习'), findsNothing);
      }
      repository.row = recording.withScreening(HabitRecordingStatus.ready, [
        const HabitClip(
          'sdk:93',
          500,
          4300,
          serverId: 93,
          kind: 'CALL',
          learningStatus: 'ready',
        ),
        const HabitClip('sdk:94', 5000, 8800, serverId: 94),
      ]);
      repository.associations = {
        'sdk:93': const HabitAssociation(contact: contact),
        'sdk:94': const HabitAssociation(skipped: true),
      };
      repository.arrivals.add(null);
      await tester.pumpAndSettle();
      expect(find.text('已整理'), findsOneWidget);
      final organizedBadge = find.ancestor(
        of: find.text('已学习'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.child is Padding &&
              (widget.child as Padding).child is Text,
        ),
      );
      expect(organizedBadge, findsOneWidget);
      final badge = tester.widget<DecoratedBox>(organizedBadge);
      expect(
        (badge.decoration as BoxDecoration).color,
        const Color(0xffeaf7f0),
      );
      final badgeLabel = (badge.child as Padding).child! as Text;
      expect(badgeLabel.style!.color, const Color(0xff398461));
      playbackCalls.clear();
      await tester.tap(find.text(recording.name));
      await tester.pumpAndSettle();
      expect(find.text('录音详情'), findsOneWidget);
      expect(find.text('录音转写'), findsNothing);
      expect(find.text('情绪时间轴'), findsNothing);
      expect(find.textContaining('逐句转写'), findsNothing);
      expect(find.textContaining('已归入该联系人'), findsNothing);
      expect(find.text('更改联系人'), findsOneWidget);
      expect(find.text('查看完整录音'), findsOneWidget);
      expect(find.text('片段 1'), findsOneWidget);
      expect(find.text('片段 2'), findsNothing);
      expect(
        playbackCalls.where((c) => c.method == 'preparePlayback'),
        isEmpty,
      );
      await preview.capture(tester, '1885-organized-detail');

      await tester.tapAt(tester.getCenter(slider));
      await tester.pumpAndSettle();
      final savedPosition = position;
      expect(savedPosition, greaterThan(0));

      await tester.tap(find.text('查看完整录音'));
      await tester.pumpAndSettle();
      expect(slider, findsNWidgets(2));
      expect(playing, isFalse);
      await tester.tap(find.byTooltip('播放完整录音'));
      await tester.pumpAndSettle();
      expect(playing, isTrue);
      expect(
        playbackCalls
            .lastWhere((c) => c.method == 'preparePlayback')
            .arguments['start'],
        0,
      );
      expect(tester.widget<Slider>(slider.first).value, savedPosition);
      await preview.capture(tester, '1885-organized-full');

      final selectedSlider = tester.getRect(slider.first);
      await tester.tapAt(
        Offset(
          selectedSlider.left + selectedSlider.width * 0.7,
          selectedSlider.center.dy,
        ),
      );
      await tester.pumpAndSettle();
      final adjustedPosition = tester.widget<Slider>(slider.first).value;
      expect(adjustedPosition, greaterThan(savedPosition));
      expect(find.byTooltip('暂停'), findsOneWidget);
      expect(position, 0);

      await tester.tap(find.byTooltip('试听所选片段'));
      await tester.pumpAndSettle();
      expect(playing, isTrue);
      expect(position, adjustedPosition);

      await tester.tap(find.bySemanticsLabel(RegExp('未找到对应通话.*试听片段 2')));
      await tester.pumpAndSettle();
      expect(slider, findsOneWidget);
      expect(playing, isTrue);
      expect(position, 0);
      expect(find.text('片段 2'), findsOneWidget);
      expect(find.text('已跳过'), findsOneWidget);
      expect(find.text('恢复片段'), findsOneWidget);
      expect(find.text('更改联系人'), findsNothing);
      expect(find.textContaining('学习失败'), findsNothing);
      await preview.capture(tester, '1885-skipped');
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.text('暂无待关联录音'), findsOneWidget);
      expect(find.text('已整理'), findsOneWidget);
      expect(find.text('已学习'), findsOneWidget);

      repository.row = recording.withScreening(HabitRecordingStatus.ready, []);
      repository.associations = {};
      repository.arrivals.add(null);
      await tester.pumpAndSettle();
      expect(find.text('保留的原声'), findsOneWidget);
      expect(find.text('已整理'), findsNothing);
      await preview.capture(tester, '1885-original-list');
      await tester.tap(find.text(recording.name));
      await tester.pumpAndSettle();
      expect(find.text('没有适合学习的片段。原录音已保留。'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('关联已有联系人'), findsNothing);
      await preview.capture(tester, '1885-original-collapsed');
      await tester.tap(find.text('查看完整录音'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsOneWidget);
      await tester.tap(find.text('查看完整录音'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
    },
  );
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.source, {required this.dropUploadResponse});
  final Map<String, dynamic> source;
  final bool dropUploadResponse;
  int uploads = 0;
  int referenceRegistrations = 0;
  bool referenceAvailable = false;
  bool cloneReady = true;
  bool referenceCheckUnavailable = false;
  bool rotateReferenceOnDownload = false;
  String referenceId = 'fixture-reference';
  CertifiedCloneRecording? restoredRecording;
  final requests = <RequestOptions>[];
  final uploadMetadata = <String>[];
  final uploadRequestIds = <Object?>[];
  int selections = 0;
  bool loseSelectionResponse = false;
  bool selectionConflict = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    final clone = options.uri.path.endsWith('/voice-clone/models');
    expect(options.uri.host, 'sdk.example.test');
    expect(options.headers['Authorization'], 'Bearer fixture');
    expect(options.headers['X-Sign'], isNotEmpty);
    Object? payload = source;
    var status = 200;
    if (clone) {
      payload = {
        'code': 0,
        'data': {
          'models': [
            {
              'modelId': 'QWEN_OMNI_PLUS',
              'current': {
                'modelId': 'QWEN_OMNI_PLUS',
                'status': cloneReady ? 'READY' : 'NONE',
                'providerAssetId': cloneReady ? 'fixture-clone' : '',
              },
            },
          ],
        },
      };
    } else if (options.uri.path.endsWith(
      '/personal-certified-recording/$referenceId/download',
    )) {
      final recording = restoredRecording!;
      if (rotateReferenceOnDownload) {
        rotateReferenceOnDownload = false;
        referenceId = 'replacement-reference';
        payload = {'code': 'AC0005', 'data': null};
      } else {
        payload = {
          'code': 0,
          'data': {
            'audio': base64Encode(recording.audio),
            'audioSha256': recording.audioSha256,
            'personFingerprint': recording.personFingerprint,
            'scriptVersion': recording.scriptVersion,
            'receipt': recording.receipt,
          },
        };
      }
    } else if (options.uri.path.endsWith('/recording-sources/reference')) {
      if (referenceCheckUnavailable) {
        expect(options.method, 'GET');
        return ResponseBody.fromString(
          '{"detail":"temporarily unavailable"}',
          503,
        );
      }
      expect(
        options.method,
        'GET',
        reason: 'learning must not register an account reference',
      );
      payload = {
        'available': referenceAvailable,
        'referenceId': referenceAvailable ? referenceId : null,
        'expiresAtMs': referenceAvailable
            ? DateTime.now()
                  .add(const Duration(hours: 1))
                  .millisecondsSinceEpoch
            : null,
      };
    } else if (options.method == 'POST') {
      uploads++;
      final form = options.data as FormData;
      expect(form.files.map((part) => part.key), [
        'file',
        'reference',
        'metadata',
      ]);
      final bytes = await stream!.expand((chunk) => chunk).toList();
      final body = utf8.decode(bytes, allowMalformed: true);
      expect(body, contains('"processingMode":"FULL_AUDIO"'));
      expect(body, contains('"receipt":"fixture-receipt"'));
      expect(body, contains('"personFingerprint":"fixture-person"'));
      expect(body, isNot(contains('"referenceId"')));
      expect(body, contains('"callWindows":[{"startMs":10000,"endMs":15000}]'));
      uploadMetadata.add(
        const LineSplitter()
            .convert(body)
            .singleWhere((line) => line.startsWith('{"processingMode"')),
      );
      uploadRequestIds.add(options.headers['X-Reqid']);
      if (uploads > 1 && dropUploadResponse) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      status = uploads == 1 ? 429 : 503;
      payload = {'detail': uploads == 1 ? 'busy' : 'result unavailable'};
    } else if (options.method == 'PUT') {
      selections++;
      expect(options.uri.path, endsWith('/watch-segments/93/selection'));
      if (selectionConflict) {
        expect(jsonDecode(options.data as String), {
          'action': 'SKIP',
          'version': 1,
        });
        final part = (source['parts'] as List).single as Map<String, dynamic>;
        source['parts'] = [
          {
            ...part,
            'version': 2,
            'status': 'ready',
            'phone': '13800000002',
            'name': '新联系人',
          },
        ];
        return ResponseBody.fromString(
          '{"detail":"version conflict"}',
          409,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      expect(jsonDecode(options.data as String), {
        'action': 'LINK',
        'version': 0,
        'phone': '13800000001',
        'name': '测试',
      });
      final accepted = {
        'id': 93,
        'version': 1,
        'status': 'processing',
        'phone': '13800000001',
        'name': '测试',
      };
      final parts = source['parts'] as List;
      source['parts'] = [
        {...(parts.first as Map<String, dynamic>), ...accepted},
        ...parts.skip(1),
      ];
      if (loseSelectionResponse) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      payload = accepted;
    } else if (options.uri.path.endsWith('/habits')) {
      payload = {'contacts': []};
    } else if (uploads < 2) {
      expect(options.uri.queryParameters['recordingSha256'], source['sha256']);
      expect(options.uri.queryParameters['allowMissing'], 'true');
      return ResponseBody.fromString('', 204);
    }
    return ResponseBody.fromString(
      jsonEncode(payload),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Signing implements C1CredentialSource {
  @override
  Future<C1Credentials> read(ApiService service) async => const C1Credentials(
    apiKey: 'fixture',
    secret: 'fixture',
    deviceId: '33333333-3333-4333-8333-333333333333',
    clientContext: 'e30',
  );
}

class _Session implements AccountSession {
  @override
  AccountCredentials get credentials =>
      const AccountCredentials('fixture', 'fixture', 1);
  @override
  Future<void> rejectSession(AccountCredentials expected) async {}
  @override
  Future<bool> replaceToken(AccountCredentials expected, String token) async =>
      false;
}

class _Blobs implements CertifiedRecordingBlobStore {
  _Blobs(this.value);
  Uint8List? value;
  int reads = 0;
  @override
  Future<void> clear() async => value = null;
  @override
  Future<Uint8List?> read() async {
    reads++;
    return value;
  }

  @override
  Future<void> replace(Uint8List payload) async => value = payload;
}

class _Download implements CertifiedRecordingDownload {
  @override
  Future<Uint8List> download(CloneRecordingGrant grant) =>
      throw UnimplementedError();
}

class _ScreenFixture implements HabitRepository {
  _ScreenFixture(this.row);
  HabitRecording row;
  Map<String, HabitAssociation> associations = {};
  final arrivals = StreamController<void>.broadcast();

  @override
  Future<HabitLibrary> load() async =>
      HabitLibrary(recordings: [row], associations: associations);
  @override
  Future<HabitWatchSyncReceipt> requestWatchSync() async =>
      (status: HabitWatchSync.requested, batchId: 'unused-batch');
  @override
  Future<void> save(HabitLibrary library) async => throw UnimplementedError();
  @override
  Stream<void> get watchArrivals => arrivals.stream;
}
