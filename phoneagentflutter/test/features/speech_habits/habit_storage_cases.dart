part of 'server_habit_recording_test.dart';

void _testHabitStorage() {
  test(
    'storage accepts the server duration tolerance for learned originals',
    () async {
      final fixture = _StorageFixture();
      addTearDown(fixture.close);
      final inbox = _StorageInbox();
      final repository = fixture.open(inbox);
      addTearDown(repository.close);
      final folder = await Directory.systemTemp.createTemp('habit-storage-');
      addTearDown(() => folder.delete(recursive: true));

      final ids = <int, String>{};
      for (final difference in [96, -1000, 1000, 1001]) {
        final id = await inbox.add(
          folder,
          fixture,
          ageInDays: 1,
          statuses: ['ready'],
          durationMs: 26096,
        );
        fixture.sources[inbox.sourceId(id)]!['durationMs'] = 26096 + difference;
        ids[difference] = id;
      }
      final expected = [ids[96]!, ids[-1000]!, ids[1000]!];
      final overview = await repository.storageOverview();
      expect(overview.clearable.keys, unorderedEquals(expected));
      expect(await repository.clearLearned(overview), (
        releasedBytes: 9,
        incomplete: false,
      ));
      expect(inbox.releases, unorderedEquals(expected));
      expect(inbox.recordings[ids[1001]!]!.hasOriginal, isTrue);
    },
  );

  test(
    'storage revalidates entire sources, retains metadata and scopes expiry',
    () async {
      final fixture = _StorageFixture();
      addTearDown(fixture.close);
      final inbox = _StorageInbox();
      final repository = fixture.open(inbox);
      addTearDown(repository.close);
      final folder = await Directory.systemTemp.createTemp('habit-storage-');
      addTearDown(() => folder.delete(recursive: true));
      final learned = await inbox.add(
        folder,
        fixture,
        ageInDays: 10,
        statuses: ['ready'],
      );
      final skipped = await inbox.add(
        folder,
        fixture,
        ageInDays: 10,
        statuses: ['ready', 'skipped'],
      );
      final empty = await inbox.add(
        folder,
        fixture,
        ageInDays: 10,
        statuses: [],
      );
      final recent = await inbox.add(
        folder,
        fixture,
        ageInDays: 2,
        statuses: ['ready'],
      );
      final stale = await inbox.add(
        folder,
        fixture,
        ageInDays: 10,
        statuses: ['ready'],
      );
      final unavailable = await inbox.add(
        folder,
        fixture,
        ageInDays: 10,
        statuses: ['ready'],
      );
      final staleSource = fixture.sources[inbox.sourceId(stale)]!;
      (staleSource['parts'] as List).first['status'] = 'processing';
      fixture.unavailable.add(inbox.sourceId(unavailable));
      // The source query may omit lines delivered by an earlier selection.
      (fixture.sources[inbox.sourceId(learned)]!['parts'] as List).first.remove(
        'lines',
      );

      final before = await repository.storageOverview();
      expect(before.days, 0);
      expect(before.totalBytes, 18);
      expect(before.clearable.keys, unorderedEquals([learned, recent]));
      final saved = await repository.setRetentionDays(7);
      expect(saved, (releasedBytes: 3, incomplete: true));
      expect(inbox.releases, [learned]);
      expect(await repository.checkExpired(), (
        releasedBytes: 0,
        incomplete: true,
      ));
      for (final id in [skipped, empty, recent, stale, unavailable]) {
        expect(inbox.recordings[id]!.hasOriginal, isTrue);
      }
      final cleared = (await repository.load()).recordings.singleWhere(
        (row) => row.id == learned,
      );
      expect(cleared.hasOriginal, isFalse);
      expect(cleared.clips.single.learningStatus, 'ready');
      expect(cleared.clips.single.ownerTranscript, ['本人测试转写']);
      expect(
        (await repository.load())
            .association(cleared.clips.single)
            .contact
            ?.phone,
        '13800000001',
      );
      final rebound =
          (fixture.sources[inbox.sourceId(learned)]!['parts'] as List).first
              as Map;
      rebound
        ..['version'] = 3
        ..['phone'] = '13800000002'
        ..['lines'] = [];
      await repository.advance(
        poll: false,
        reconcile: true,
        publish: () async {},
      );
      final reloaded = await repository.load();
      final updated = reloaded.recordings.singleWhere(
        (row) => row.id == learned,
      );
      expect(updated.clips.single.ownerTranscript, ['本人测试转写']);
      expect(
        reloaded.association(updated.clips.single).contact?.phone,
        '13800000002',
      );

      final manual = await repository.storageOverview();
      final newlyLearned = await inbox.add(
        folder,
        fixture,
        ageInDays: 1,
        statuses: ['ready'],
      );
      (fixture.sources[inbox.sourceId(recent)]!['parts'] as List)
              .first['status'] =
          'unassigned';
      expect(await repository.clearLearned(manual), (
        releasedBytes: 0,
        incomplete: true,
      ));
      expect(inbox.recordings[newlyLearned]!.hasOriginal, isTrue);
      final current = await repository.storageOverview();
      expect(await repository.clearLearned(current), (
        releasedBytes: 3,
        incomplete: false,
      ));
      expect(inbox.releases, [learned, newlyLearned]);
      expect(
        fixture.requests.every((request) => request.method == 'GET'),
        isTrue,
      );

      final anotherAccount = fixture.open(_StorageInbox('other-fixture'));
      addTearDown(anotherAccount.close);
      expect((await anotherAccount.storageOverview()).days, 0);
      expect((await anotherAccount.storageOverview()).totalBytes, 0);
    },
  );

  testWidgets(
    'management follows Demo confirmation, cancel, custom days and release',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = _StorageFixture();
      addTearDown(fixture.close);
      final repo = _StoragePageRepository(fixture);
      addTearDown(repo.close);
      addTearDown(repo.arrivals.close);
      final preview = HabitRenderPreview();
      await preview.loadFonts(tester);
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
              theme: ThemeData(
                fontFamily: preview.enabled ? 'HabitAuditText' : null,
              ),
              home: const HabitHomePage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('录音管理'));
      await tester.pumpAndSettle();
      expect(repo.expiryChecks, 1);
      expect(find.textContaining('当前 PhoneAgent 账号'), findsNothing);
      expect(find.text('本机原声 3.8 MB · 可清理 0 KB'), findsOneWidget);
      repo.learned = true;
      repo.arrivals.add(null);
      await tester.pumpAndSettle();
      expect(find.text('本机原声 3.8 MB · 可清理 384 KB'), findsOneWidget);
      await preview.capture(tester, '1885-storage');
      await tester.tap(find.text('7 天'));
      await tester.pumpAndSettle();
      expect(find.text('更改原声保留时长？'), findsOneWidget);
      await preview.capture(tester, '1885-storage-policy');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.days, 0);
      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), '3651');
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '保存'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), '14');
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(repo.days, 14);
      expect(find.text('保留时长已更新'), findsOneWidget);
      expect(find.text('14 天'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('保留时长已更新'), findsNothing);
      await tester.tap(find.text('自定义'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '14',
      );
      await tester.enterText(find.byType(TextField), '40');
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.days, 14);
      expect(find.text('14 天'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      final clear = find.widgetWithText(TextButton, '清理已学习的原声');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('清理已学习的原声？'), findsOneWidget);
      expect(find.textContaining('384 KB。清理后无法再播放这些原声。'), findsOneWidget);
      await preview.capture(tester, '1885-storage-clear');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.clears, 0);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(repo.clears, 1);
      expect(tester.widget<TextButton>(clear).onPressed, isNull);
      expect(find.text('已释放 384 KB'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('已释放 384 KB'), findsNothing);
    },
  );
}

class _StorageFixture implements HttpClientAdapter {
  _StorageFixture() {
    account = AccountApi(
      AppConfig.parse(
        environment: 'dev',
        apiBaseUrl: 'https://agent.example.test/',
        sdkApiBaseUrl: 'https://sdk.example.test/',
      ),
      _Session(),
      client: Dio()..httpClientAdapter = this,
      signing: C1Transport(_Signing()),
    );
  }
  late final AccountApi account;
  final sources = <int, Map<String, dynamic>>{};
  final unavailable = <int>{};
  final requests = <RequestOptions>[];
  final blobs = CertifiedRecordingRepository(
    binding: 'fixture',
    blobs: _Blobs(null),
    downloads: _Download(),
    isCurrent: () => true,
  );

  ServerHabitRepository open(_StorageInbox inbox) =>
      ServerHabitRepository(inbox, ApiHabitRecordings(account), blobs);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    final id = int.parse(options.uri.pathSegments.last);
    return ResponseBody.fromString(
      jsonEncode(
        unavailable.contains(id) ? {'detail': 'unavailable'} : sources[id],
      ),
      unavailable.contains(id) ? 503 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) => blobs.close();
}

class _StorageInbox extends IosHabitRepository {
  _StorageInbox([super.owner = 'fixture']);

  final recordings = <String, HabitRecording>{};
  Map<String, dynamic> state = {};
  final releases = <String>[];
  int days = 0;

  int sourceId(String id) => (state[id]['source']['id'] as int);

  Future<String> add(
    Directory folder,
    _StorageFixture fixture, {
    required int ageInDays,
    required List<String> statuses,
    int durationMs = 10000,
  }) async {
    final number = fixture.sources.length + 1;
    final id = 'recording-$number';
    final bytes = [number, 2, 3];
    final file = await File('${folder.path}/$id.m4a').writeAsBytes(bytes);
    final recording = HabitRecording(
      id: id,
      name: file.uri.pathSegments.last,
      path: file.path,
      startedAt: DateTime.now().toUtc().subtract(Duration(days: ageInDays)),
      durationMs: durationMs,
      source: 'Apple Watch',
      originalBytes: bytes.length,
    );
    recordings[id] = recording;
    final digest = sha256.convert(bytes).toString();
    final source = {
      'id': number,
      'sha256': digest,
      'recordedAtMs': recording.startedAt.millisecondsSinceEpoch,
      'durationMs': recording.durationMs,
      'status': 'ready',
      'recommendationsReady': true,
      'parts': [
        for (final (index, status) in statuses.indexed)
          {
            'id': number * 10 + index,
            'startMs': index * 2000,
            'endMs': (index + 1) * 2000,
            'kind': 'CALL',
            'voice': 'OWNER',
            'linkable': true,
            'version': 2,
            'status': status,
            'phone': status == 'ready' ? '13800000001' : null,
            'name': status == 'ready' ? '测试联系人' : null,
            if (status == 'ready')
              'lines': [
                {'speaker': 'me', 'text': '本人测试转写'},
                {'speaker': 'them', 'text': '对方测试转写'},
              ],
          },
      ],
    };
    fixture.sources[number] = source;
    state[id] = {
      'recording': {...recording.toMap(), 'path': ''},
      'source': jsonDecode(jsonEncode(source)),
      'digest': digest,
      'windows': [],
    };
    return id;
  }

  @override
  Future<HabitLibrary> load() async =>
      HabitLibrary(recordings: recordings.values.toList());
  @override
  Future<int> retentionDays() async => days;
  @override
  Future<void> saveRetentionDays(int days) async => this.days = days;
  @override
  Future<Map<String, dynamic>> readScreeningState() async =>
      jsonDecode(jsonEncode(state)) as Map<String, dynamic>;
  @override
  Future<void> writeScreeningState(Map<String, dynamic> value) async =>
      state = value;
  @override
  Future<int> clearOriginal(String id, String digest) async {
    final row = recordings[id]!;
    expect(state[id]['digest'], digest);
    await File(row.path).delete();
    recordings.remove(id);
    releases.add(id);
    return row.originalBytes;
  }
}

class _StoragePageRepository extends ServerHabitRepository {
  _StoragePageRepository(_StorageFixture fixture)
    : super(
        _StorageInbox(),
        ApiHabitRecordings(fixture.account),
        fixture.blobs,
      );

  int days = 0, clears = 0, expiryChecks = 0;
  bool learned = false;
  final arrivals = StreamController<void>.broadcast();

  @override
  Stream<void> get watchArrivals => arrivals.stream;
  @override
  Future<HabitLibrary> load() async => HabitLibrary(
    recordings: [
      HabitRecording(
        id: 'recording',
        name: 'sample.wav',
        path: 'fixture',
        startedAt: DateTime.utc(2026),
        durationMs: 1000,
        source: 'Apple Watch',
        originalBytes: clears == 0 ? 393216 : 0,
        status: HabitRecordingStatus.ready,
        displayClips: [
          HabitClip(
            'sdk:1',
            0,
            1000,
            serverId: 1,
            learningStatus: learned ? 'ready' : 'processing',
          ),
        ],
      ),
    ],
  );
  @override
  Future<void> advance({
    required bool poll,
    String? retryRecordingId,
    bool reconcile = false,
    required Future<void> Function() publish,
  }) async {}
  @override
  Future<HabitStorageOverview> storageOverview() async => HabitStorageOverview(
    days: days,
    totalBytes: clears == 0 ? 3984589 : 3591373,
    clearable: clears == 0 && learned ? {'recording': 393216} : {},
  );
  @override
  Future<HabitStorageCleanup> checkExpired() async {
    expiryChecks++;
    return (releasedBytes: 0, incomplete: false);
  }

  @override
  Future<HabitStorageCleanup> setRetentionDays(int days) async {
    this.days = days;
    return (releasedBytes: 0, incomplete: false);
  }

  @override
  Future<HabitStorageCleanup> clearLearned(
    HabitStorageOverview confirmed,
  ) async {
    clears++;
    return (releasedBytes: confirmed.clearableBytes, incomplete: false);
  }
}
