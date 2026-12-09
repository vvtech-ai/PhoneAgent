part of 'server_habit_recording_test.dart';

void _testNewHabitContract() {
  testWidgets('learned segments stay green when selection moves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preview = HabitRenderPreview();
    await preview.loadFonts(tester);
    final original = HabitRecording(
      id: 'timeline',
      name: '时间轴.m4a',
      path: '',
      startedAt: DateTime.utc(2026),
      durationMs: 12000,
      source: 'Apple Watch',
    );
    final repo = _ScreenFixture(
      original.withScreening(HabitRecordingStatus.ready, const [
        HabitClip('learned', 0, 4000, serverId: 1, learningStatus: 'ready'),
        HabitClip('failed', 4000, 8000, serverId: 2, learningStatus: 'failed'),
        HabitClip('skipped', 8000, 12000, serverId: 3, learningStatus: 'ready'),
      ]),
    )..associations = const {
        'learned': HabitAssociation(contact: HabitContact('甲', '13800000001')),
        'failed': HabitAssociation(contact: HabitContact('乙', '13800000002')),
        'skipped': HabitAssociation(skipped: true),
      };
    addTearDown(repo.arrivals.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          habitOwnerProvider.overrideWithValue('fixture'),
          habitOwnerBindingProvider.overrideWith((_) async {}),
          habitRepositoryProvider.overrideWithValue(repo),
        ],
        child: RepaintBoundary(
          key: preview.key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: preview.enabled ? 'HabitAuditText' : null,
            ),
            home: const HabitRecordingPage(recordingId: 'timeline'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder part(int index) => find.byWidgetPredicate(
      (widget) => widget is Semantics &&
          (widget.properties.label?.contains('选择片段 $index，') ?? false),
    );
    BoxDecoration decoration(int index) {
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: part(index), matching: find.byType(DecoratedBox)),
      );
      return box.decoration as BoxDecoration;
    }

    const green = Color(0xff25a575);
    expect(decoration(1).color, green);
    expect(decoration(1).border, isNotNull);
    expect(decoration(2).color, isNot(green));
    expect(decoration(3).color, isNot(green));
    await preview.capture(tester, 'v25-timeline-learned-selected');

    await tester.tap(part(2));
    await tester.pumpAndSettle();
    expect(decoration(1).color, green);
    expect(decoration(1).border, isNull);
    expect(decoration(2).color, const Color(0xff3478c8));
    await preview.capture(tester, 'v25-timeline-other-selected');
  });

  test('missing local reference requests certification without uploading', () async {
    final fixture = _EntryContractFixture();
    addTearDown(fixture.close);
    final inbox = _StorageInbox();
    final repository = fixture.open(inbox);
    addTearDown(repository.close);
    final folder = await Directory.systemTemp.createTemp('habit-no-reference-');
    addTearDown(() => folder.delete(recursive: true));
    final id = await inbox.add(folder, fixture, ageInDays: 0, statuses: []);
    final source = fixture.sources[inbox.sourceId(id)]!;
    source['status'] = 'needs_reference';
    source['error'] = 'NEEDS_REFERENCE';
    source['recommendationsReady'] = false;
    inbox.state[id]['source'] = jsonDecode(jsonEncode(source));
    await repository.advance(poll: true, publish: () async {});
    expect((await repository.load()).recordings.single.status,
        HabitRecordingStatus.needsCertification);
    expect(fixture.requests.every((request) => request.method == 'GET'), isTrue);
  });

  for (final error in [
    '录音语音服务尚未配置',
    '已选分人转写模型不可用，请检查管理后台的模型配置和凭据',
  ]) {
    test('reference resupply preserves analysis error: $error', () async {
      final fixture = _StorageFixture();
      addTearDown(fixture.close);
      final inbox = _StorageInbox();
      final repository = fixture.open(inbox);
      addTearDown(repository.close);
      final folder = await Directory.systemTemp.createTemp('habit-error-');
      addTearDown(() => folder.delete(recursive: true));
      final id = await inbox.add(folder, fixture, ageInDays: 0, statuses: []);
      final source = fixture.sources[inbox.sourceId(id)]!;
      source['status'] = 'needs_reference';
      if (error != null) source['error'] = error;
      source['recommendationsReady'] = false;
      final expected = error == null || error == 'NEEDS_REFERENCE'
          ? '本次分析需要重新提交认证原声，请点击重新检查'
          : error;

      // An in-progress task can fail and have its temporary reference cleaned.
      inbox.state[id]['source']['status'] = 'processing';
      inbox.state[id]['source']['recommendationsReady'] = false;
      await repository.advance(poll: true, publish: () async {});
      final updated = (await repository.load()).recordings.single;
      expect(updated.status, HabitRecordingStatus.failed);
      expect(updated.screeningMessage, expected);

      // Reopening reads the persisted source without the in-memory failure.
      final reopened = fixture.open(inbox);
      addTearDown(reopened.close);
      expect((await reopened.load()).recordings.single.screeningMessage, expected);
      expect(
        fixture.requests.every((request) => request.method == 'GET'),
        isTrue,
      );
    });
  }

  for (final cachedStatus in ['processing', 'needs_reference', 'failed']) {
    test('expired reference automatically resumes original $cachedStatus task', () async {
      final fixture = _ReferenceRecoveryFixture();
      addTearDown(fixture.close);
      final inbox = _StorageInbox();
      final folder = await Directory.systemTemp.createTemp('habit-recovery-');
      addTearDown(() => folder.delete(recursive: true));
      final audio = Uint8List.fromList(ascii.encode('RIFF0000WAVE'));
      final certification = CertifiedRecordingRepository(
        binding: 'fixture',
        blobs: _Blobs(CertifiedRecordingCodec.encode('fixture', CertifiedCloneRecording(
          audio: audio,
          audioSha256: sha256.convert(audio).toString(),
          personFingerprint: 'fixture-person',
          scriptVersion: '1',
          receipt: 'fixture-receipt',
        ))),
        downloads: _Download(),
        isCurrent: () => true,
      );
      addTearDown(certification.close);
      ServerHabitRepository open() => ServerHabitRepository(
        inbox, ApiHabitRecordings(fixture.account), certification,
      );
      final repository = open();
      addTearDown(repository.close);
      final id = await inbox.add(folder, fixture, ageInDays: 0, statuses: []);
      final sourceId = inbox.sourceId(id);
      final source = fixture.sources[sourceId]!;
      source['status'] = cachedStatus == 'failed' ? 'failed' : 'needs_reference';
      source['error'] = cachedStatus == 'failed' ? '录音语音服务尚未配置' : 'NEEDS_REFERENCE';
      source['recommendationsReady'] = false;
      inbox.state[id]['source']['status'] = cachedStatus;
      inbox.state[id]['source']['recommendationsReady'] = false;
      if (cachedStatus == 'needs_reference') {
        inbox.state[id]['source']['error'] = 'NEEDS_REFERENCE';
      }
      String? otherId;
      if (cachedStatus == 'failed') {
        otherId = await inbox.add(folder, fixture, ageInDays: 1, statuses: []);
        final other = fixture.sources[inbox.sourceId(otherId)]!;
        other['status'] = 'failed';
        other['error'] = '录音语音服务尚未配置';
        other['recommendationsReady'] = false;
        inbox.state[otherId]['source'] = jsonDecode(jsonEncode(other));
      }
      await repository.advance(
        poll: true,
        retryRecordingId: cachedStatus == 'failed' ? id : null,
        publish: () async {},
      );
      expect(fixture.uploads, 1);
      expect(inbox.sourceId(id), sourceId);
      final rows = (await repository.load()).recordings;
      expect(
        rows.singleWhere((row) => row.id == id).status,
        HabitRecordingStatus.processing,
      );
      if (otherId != null) {
        expect(
          rows.singleWhere((row) => row.id == otherId).status,
          HabitRecordingStatus.failed,
        );
        expect(
          fixture.requests.any((r) => r.uri.path.endsWith('/recording-sources/2')),
          isFalse,
        );
      }

      // A second expiry uploads again; an upload failure is not retried by polling.
      final updatedAudio = Uint8List.fromList(ascii.encode('RIFF-new-original-WAVE'));
      await certification.blobs.replace(CertifiedRecordingCodec.encode('fixture', CertifiedCloneRecording(
        audio: updatedAudio, audioSha256: sha256.convert(updatedAudio).toString(),
        personFingerprint: 'fixture-person', scriptVersion: '1', receipt: 'new-receipt',
      )));
      fixture.expectedReceipt = 'new-receipt';
      source['status'] = 'needs_reference';
      source['error'] = 'NEEDS_REFERENCE';
      fixture.failUpload = true;
      await repository.advance(poll: true, publish: () async {});
      expect(fixture.uploads, 2);
      expect(inbox.sourceId(id), sourceId);
      await repository.advance(poll: true, publish: () async {});
      expect(fixture.uploads, 2);
      final reopened = open();
      addTearDown(reopened.close);
      await reopened.advance(poll: true, publish: () async {});
      expect(fixture.uploads, 2);
      fixture.failUpload = false;
      await reopened.advance(poll: true, retryRecordingId: id, publish: () async {});
      expect(fixture.uploads, 3);
      expect(inbox.sourceId(id), sourceId);
      expect(inbox.state[id]['referenceRecoveryFailed'], isNull);
    });
  }

  test(
    'entry uses local original even when server status is unavailable',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final fixture = _EntryContractFixture();
      addTearDown(fixture.close);
      final recordings = _Blobs(null);
      final local = CertifiedRecordingRepository(
        binding: 'fixture',
        blobs: recordings,
        downloads: _Download(),
        isCurrent: () => true,
      );
      addTearDown(local.close);
      final container = ProviderContainer(
        overrides: [
          loginEpochProvider.overrideWithValue(1),
          habitOwnerProvider.overrideWithValue('fixture'),
          accountApiProvider.overrideWithValue(fixture.account),
          certifiedRecordingRepositoryProvider.overrideWithValue(local),
        ],
      );
      addTearDown(container.dispose);
      final listener = container.listen(habitEntryReadyProvider, (_, _) {});
      addTearDown(listener.close);
      expect(await container.read(habitEntryReadyProvider.future), isFalse);
      expect(fixture.calls, ['reference']);

      fixture.cloneReady = true;
      expect(await container.refresh(habitEntryReadyProvider.future), isFalse);
      expect(fixture.calls, ['reference', 'reference']);

      fixture.referenceStatus = 503;
      await expectLater(
        container.refresh(habitEntryReadyProvider.future),
        throwsA(
          isA<ApiHttpFailure>().having((e) => e.statusCode, 'status', 503),
        ),
      );

      fixture.referenceStatus = 200;
      fixture.referenceAvailable = true;
      expect(await container.refresh(habitEntryReadyProvider.future), isTrue);

      final audio = Uint8List.fromList(ascii.encode('RIFF0000WAVE'));
      recordings.value = CertifiedRecordingCodec.encode(
        'fixture',
        CertifiedCloneRecording(
          audio: audio,
          audioSha256: sha256.convert(audio).toString(),
          personFingerprint: 'fixture-person',
          scriptVersion: '1',
          receipt: 'fixture-receipt',
        ),
      );
      fixture.referenceAvailable = false;
      fixture.referenceStatus = 503;
      fixture.calls.clear();
      expect(await container.refresh(habitEntryReadyProvider.future), isTrue);
      expect(fixture.calls, isEmpty);
    },
  );

  test(
    'owner transcript uses the part endpoint and survives source refresh and cleanup',
    () async {
      final fixture = _EntryContractFixture();
      addTearDown(fixture.close);
      final inbox = _StorageInbox();
      final repository = fixture.open(inbox);
      addTearDown(repository.close);
      final folder = await Directory.systemTemp.createTemp(
        'habit-owner-lines-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final id = await inbox.add(
        folder,
        fixture,
        ageInDays: 2,
        statuses: ['ready'],
      );
      final source = fixture.sources[inbox.sourceId(id)]!;
      ((source['parts'] as List).single as Map).remove('lines');
      final lines = await repository.ownerTranscript(
        recordingId: id,
        partId: 10,
        phone: '13800000001',
        version: 2,
        durationMs: 2000,
      );
      expect(lines.single.text, '由片段接口返回的本人转写');
      expect(lines.single.startMs, 200);
      expect(lines.single.tone, 0.6);
      await repository.advance(
        poll: false,
        reconcile: true,
        publish: () async {},
      );
      final overview = await repository.storageOverview();
      await repository.clearLearned(overview);
      final record = (await repository.load()).recordings.single;
      expect(record.hasOriginal, isFalse);
      expect(record.clips.single.ownerTranscript, ['由片段接口返回的本人转写']);
    },
  );

  testWidgets('iOS entry distinguishes missing, query failure and access', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preview = HabitRenderPreview();
    await preview.loadFonts(tester);
    final repository = _ScreenFixture(
      HabitRecording(
        id: 'fixture',
        name: '录音.m4a',
        path: '',
        startedAt: DateTime.utc(2026),
        durationMs: 2000,
        source: 'Apple Watch',
        status: HabitRecordingStatus.pending,
      ),
    );
    addTearDown(repository.arrivals.close);
    var failures = 0;
    final container = ProviderContainer(
      overrides: [
        loginEpochProvider.overrideWithValue(1),
        habitOwnerProvider.overrideWithValue('fixture'),
        habitOwnerBindingProvider.overrideWith((_) async {}),
        habitRepositoryProvider.overrideWithValue(repository),
        habitEntryReadyProvider.overrideWith((_) async {
          switch (failures++) {
            case 0:
              return false;
            case 1:
              throw ApiFailure.network;
            default:
              return true;
          }
        }),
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
            home: const HabitEntryPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('连说话方式也像你'), findsOneWidget);
    expect(
      find.text('* 需先进行声音克隆，并在完成后勾选保存本人认证录音。', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('去克隆声音'), findsOneWidget);
    expect(find.text('同步录音'), findsNothing);
    await preview.capture(tester, '1885-entry-needs-clone');

    container.invalidate(habitEntryReadyProvider);
    await tester.pumpAndSettle();
    expect(find.text('暂时无法检查本人认证录音'), findsOneWidget);
    expect(find.text('去克隆声音'), findsNothing);
    await preview.capture(tester, '1885-entry-check-failed');

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('同步录音'), findsOneWidget);
    expect(find.text('录音待关联'), findsOneWidget);
  });

  testWidgets('linked owner lines remain visible after original is cleared', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preview = HabitRenderPreview();
    await preview.loadFonts(tester);
    final original = HabitRecording(
      id: 'fixture',
      name: '手表录音.m4a',
      path: 'fixture.wav',
      startedAt: DateTime.utc(2026),
      durationMs: 12000,
      source: 'Apple Watch',
    );
    final parts = [
      const HabitClip(
        'sdk:93',
        2100,
        8000,
        serverId: 93,
        version: 1,
        learningStatus: 'ready',
        kind: 'CALL',
      ),
    ];
    final screen =
        _ScreenFixture(
            original.withScreening(HabitRecordingStatus.ready, parts),
          )
          ..associations = {
            'sdk:93': const HabitAssociation(
              contact: HabitContact('陈悦', '13800000001'),
            ),
          };
    addTearDown(screen.arrivals.close);
    final adapter = _ProfileFixture();
    addTearDown(adapter.close);
    final repository = _ProfilePageRepository(adapter, screen: screen);
    addTearDown(repository.close);
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'playback'
          ? {'positionMs': 0, 'playing': true}
          : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final lines = HabitOwnerLine.read([
      {
        'who': 'me',
        'text': '我们按原时间见。',
        'start_s': 0.7,
        'end_s': 1.4,
        'tone': {'level': 0.6, 'label': '急'},
      },
      {'who': 'them', 'text': '不能出现在机主侧转写中的对方内容'},
      {'who': 'me', 'text': '这句没有语气数据', 'start_s': 1.5, 'end_s': 2.5},
    ], 5900);
    expect(lines.length, 2);
    expect(lines.last.tone, isNull);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          habitOwnerProvider.overrideWithValue('fixture'),
          habitOwnerBindingProvider.overrideWith((_) async {}),
          habitRepositoryProvider.overrideWithValue(repository),
          habitOwnerTranscriptProvider.overrideWith((_, query) async {
            expect(query.partId, 93);
            expect(query.phone, '13800000001');
            expect(query.version, 1);
            return lines;
          }),
        ],
        child: RepaintBoundary(
          key: preview.key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: preview.enabled ? 'HabitAuditText' : null,
            ),
            home: const HabitProfilePage(
              contact: HabitContact('陈悦', '13800000001'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(original.name),
      260,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(original.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text(original.name), warnIfMissed: true);
    await tester.pumpAndSettle();
    expect(find.text('录音转写'), findsOneWidget);
    expect(find.text('录音详情'), findsNothing);
    expect(find.text('录音片段'), findsNothing);
    expect(find.text('查看完整录音'), findsNothing);
    expect(find.text('更改联系人'), findsNothing);
    expect(find.text('更正说话人'), findsNothing);
    expect(find.text('情绪时间轴'), findsOneWidget);
    expect(find.text('对方'), findsNWidgets(2));
    expect(find.text('提取出的你的语气'), findsOneWidget);
    expect(find.text('逐句转写 · 点一句听原声'), findsOneWidget);
    expect(find.byTooltip('听这句'), findsOneWidget);
    expect(find.text('不能出现在机主侧转写中的对方内容'), findsNothing);
    await preview.capture(tester, '1885-owner-transcript');
    await tester.tap(find.byTooltip('听这句'));
    await tester.pumpAndSettle();
    final playback = calls.lastWhere(
      (call) => call.method == 'preparePlayback',
    );
    expect(playback.arguments['start'], 2800);
    expect(playback.arguments['end'], 3500);
    final selection = find.byKey(const ValueKey('transcript-selection'));
    final intensity = find.byKey(const ValueKey('transcript-intensity'));
    Finder inSelection(Finder child) =>
        find.descendant(of: selection, matching: child);
    expect(inSelection(find.text('我们按原时间见。')), findsOneWidget);
    expect(inSelection(find.text('0:00')), findsOneWidget);
    expect(inSelection(find.text('我')), findsOneWidget);
    expect(inSelection(find.text('急')), findsOneWidget);
    expect(inSelection(find.text('60%')), findsOneWidget);
    expect(inSelection(intensity), findsOneWidget);
    expect(intensity, findsNWidgets(3));
    await preview.capture(tester, '1885-owner-transcript-selected');

    await tester.tap(find.text('这句没有语气数据'));
    await tester.pumpAndSettle();
    expect(
      calls
          .lastWhere((call) => call.method == 'preparePlayback')
          .arguments['start'],
      3600,
    );

    expect(inSelection(find.text('这句没有语气数据')), findsOneWidget);
    expect(inSelection(intensity), findsNothing);
    final curve = tester.getRect(
      find.byKey(const ValueKey('transcript-curve')),
    );
    await tester.tapAt(Offset(curve.left + curve.width * .33, curve.center.dy));
    await tester.pumpAndSettle();
    expect(inSelection(find.text('这句没有语气数据')), findsOneWidget);

    await tester.tapAt(Offset(curve.left + curve.width * .18, curve.center.dy));
    await tester.pumpAndSettle();
    expect(inSelection(find.text('我们按原时间见。')), findsOneWidget);
    expect(
      calls
          .lastWhere((call) => call.method == 'preparePlayback')
          .arguments['end'],
      3500,
    );

    await tester.tap(find.byKey(const ValueKey(('transcript-range', 0))));
    await tester.pumpAndSettle();
    expect(
      calls
          .lastWhere((call) => call.method == 'preparePlayback')
          .arguments['start'],
      2800,
    );

    screen.row = original.withScreening(
      HabitRecordingStatus.ready,
      parts,
      originalPath: '',
    );
    screen.arrivals.add(null);
    await tester.pumpAndSettle();
    expect(find.text('本机原声已清理'), findsOneWidget);
    expect(find.text('我们按原时间见。'), findsWidgets);
    expect(find.text('这句没有语气数据'), findsOneWidget);
    expect(find.byTooltip('听这句'), findsNothing);
    expect(find.text('逐句转写'), findsOneWidget);
    final playbackRequests = calls
        .where((call) => call.method == 'preparePlayback')
        .length;
    await tester.tap(find.byKey(const ValueKey(('transcript-range', 1))));
    await tester.pumpAndSettle();
    expect(inSelection(find.text('这句没有语气数据')), findsOneWidget);
    expect(inSelection(intensity), findsNothing);
    expect(
      calls.where((call) => call.method == 'preparePlayback'),
      hasLength(playbackRequests),
    );
    expect(find.text('查看完整录音'), findsNothing);
    expect(find.text('更改联系人'), findsNothing);
    await preview.capture(tester, '1885-owner-transcript-cleared');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('关联录音'), findsOneWidget);
  });

  testWidgets(
    'transcript selection, tone palette and tracks follow each route',
    (tester) async {
      const contact = HabitContact('陈悦', '13800000001');
      final adapter = _ProfileFixture();
      addTearDown(adapter.close);
      final repository = _ProfilePageRepository(adapter);
      addTearDown(repository.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            habitOwnerProvider.overrideWithValue('fixture'),
            habitRepositoryProvider.overrideWithValue(repository),
            habitRemoteRecordingProvider.overrideWith(
              (_, id) async => {
                'id': id,
                'phone': contact.phone,
                'source': 'Apple Watch',
                'file_name': '录音 $id.m4a',
                'original_removed': true,
                'duration_s': 8,
                'lines': [
                  if (id == 1) ...[
                    {
                      'who': 'me',
                      'text': '第一条有已知语气',
                      'start_s': 1,
                      'end_s': 2,
                      'tone': {'label': '惊讶', 'level': .51},
                    },
                    {
                      'who': 'me',
                      'text': '第一条有新语气',
                      'start_s': 3,
                      'end_s': 4,
                      'tone': {'label': '坚定', 'level': .65},
                    },
                    {
                      'who': 'me',
                      'text': '同一种语气更强',
                      'start_s': 5,
                      'end_s': 6,
                      'tone': {'label': '惊讶', 'level': .75},
                    },
                    {
                      'who': 'me',
                      'text': '平稳的一句',
                      'start_s': 6,
                      'end_s': 7,
                      'tone': {'label': '平稳', 'level': .33},
                    },
                  ] else
                    {'who': 'me', 'text': '第二条没有语气', 'start_s': 2, 'end_s': 3},
                ],
              },
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    for (final id in [1, 2])
                      TextButton(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => HabitProfileRecordingPage(
                              id: id,
                              contact: contact,
                            ),
                          ),
                        ),
                        child: Text('打开录音 $id'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final selection = find.byKey(const ValueKey('transcript-selection'));
      Finder inSelection(String label) =>
          find.descendant(of: selection, matching: find.text(label));
      Future<void> chooseRange(int index) async {
        await tester.tap(find.byKey(ValueKey(('transcript-range', index))));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('打开录音 1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('transcript-curve')), findsOneWidget);
      Finder excerpt(String text) =>
          find.descendant(of: find.byType(ListTile), matching: find.text(text));
      expect(excerpt('同一种语气更强'), findsOneWidget);
      expect(excerpt('第一条有已知语气'), findsNothing);
      expect(excerpt('平稳的一句'), findsNothing);
      await chooseRange(0);
      expect(
        tester.widget<Text>(inSelection('惊讶')).style?.color,
        const Color(0xff6441ae),
      );
      expect(inSelection('51%'), findsOneWidget);
      await chooseRange(1);
      expect(
        tester.widget<Text>(inSelection('坚定')).style?.color,
        const Color(0xff2876c5),
      );
      expect(inSelection('65%'), findsOneWidget);
      expect(inSelection('惊讶'), findsNothing);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开录音 2'));
      await tester.pumpAndSettle();
      expect(find.text('录音 2.m4a'), findsOneWidget);
      expect(selection, findsNothing);
      expect(find.byKey(const ValueKey('transcript-curve')), findsNothing);
      expect(find.text('对方'), findsNWidgets(2));
      expect(find.text('提取出的你的语气'), findsNothing);
      await chooseRange(0);
      expect(inSelection('第二条没有语气'), findsOneWidget);
      expect(inSelection('0:02'), findsOneWidget);
      expect(inSelection('65%'), findsNothing);
    },
  );
}

class _ReferenceRecoveryFixture extends _EntryContractFixture {
  int uploads = 0;
  bool failUpload = false;
  String expectedReceipt = 'fixture-receipt';

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream,
      Future<void>? cancel) async {
    if (options.method != 'POST') return super.fetch(options, stream, cancel);
    uploads++;
    expect(options.uri.path, endsWith('/recording-sources/1/reference'));
    final body = utf8.decode(await stream!.expand((part) => part).toList(),
        allowMalformed: true);
    expect(body, contains('name="reference"'));
    expect(body, contains('name="file"'));
    expect(body, contains(expectedReceipt));
    expect(body, isNot(contains('"referenceId"')));
    if (failUpload) return _reply({'detail': 'unavailable'}, status: 503);
    final source = sources[1]!;
    source['status'] = 'processing';
    source.remove('error');
    return _reply(source);
  }
}

class _EntryContractFixture extends _StorageFixture {
  final calls = <String>[];
  var cloneReady = false;
  var referenceAvailable = false;
  int referenceStatus = 200;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    final path = options.uri.path;
    if (path.endsWith('/voice-clone/models')) {
      calls.add('clone');
      return _reply({
        'code': 0,
        'data': {
          'models': [
            {
              'modelId': 'QWEN_OMNI_PLUS',
              'current': {
                'modelId': 'QWEN_OMNI_PLUS',
                'status': cloneReady ? 'READY' : 'NONE',
                'providerAssetId': cloneReady ? 'ready-asset' : '',
              },
            },
          ],
        },
      });
    }
    if (path.endsWith('/recording-sources/reference')) {
      calls.add('reference');
      return _reply({
        'available': referenceAvailable,
        'referenceId': referenceAvailable ? 'ready-reference' : null,
        'expiresAtMs': referenceAvailable
            ? DateTime.now()
                  .add(const Duration(hours: 1))
                  .millisecondsSinceEpoch
            : null,
      }, status: referenceStatus);
    }
    if (path.endsWith('/recordings/10')) {
      return _reply({
        'id': 10,
        'phone': '13800000001',
        'segment': {'startMs': 0},
        'lines': [
          {
            'who': 'me',
            'text': '由片段接口返回的本人转写',
            'start_s': 0.2,
            'end_s': 1.5,
            'tone': {'level': 0.6},
          },
          {'who': 'them', 'text': '其他人的发言'},
        ],
      });
    }
    return super.fetch(options, stream, cancel);
  }

  ResponseBody _reply(Object body, {int status = 200}) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
}
