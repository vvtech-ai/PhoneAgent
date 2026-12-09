part of 'server_habit_recording_test.dart';

void _testHabitProfile() {
  test(
    'profile deletion unlinks its clips and keeps all recording originals',
    () async {
      final adapter = _ProfileFixture();
      addTearDown(adapter.close);
      final inbox = _StorageInbox();
      final repository = adapter.open(inbox);
      addTearDown(repository.close);
      final folder = await Directory.systemTemp.createTemp('habit-profile-');
      addTearDown(() => folder.delete(recursive: true));
      final exclusive = await inbox.add(
        folder,
        adapter,
        ageInDays: 2,
        statuses: ['ready'],
      );
      final shared = await inbox.add(
        folder,
        adapter,
        ageInDays: 2,
        statuses: ['ready', 'ready'],
      );
      final different =
          (adapter.sources[inbox.sourceId(shared)]!['parts'] as List).last
              as Map;
      different['phone'] = '13800000003';
      different['name'] = '另一联系人';
      inbox.state[shared]['source'] = jsonDecode(
        jsonEncode(adapter.sources[inbox.sourceId(shared)]),
      );
      final pending = await inbox.add(
        folder,
        adapter,
        ageInDays: 2,
        statuses: ['ready', 'unassigned'],
      );

      const old = HabitContact('陈悦', '13800000001');
      const updated = HabitContact('悦悦', '13800000002');
      await repository.updateContact(old, updated, const {}, []);
      expect(adapter.lastDraft, {
        'phone': '13800000002',
        'name': '悦悦',
        'tags': <Object>[],
      });
      final moved = await repository.load();
      expect(moved.clipsFor(old.phone), isEmpty);
      expect(moved.clipsFor(updated.phone), hasLength(3));
      expect(adapter.contactsPhone, updated.phone);
      final oldClip = moved.recordings
          .singleWhere((row) => row.id == exclusive)
          .clips
          .single;
      await repository.deleteProfile(updated);
      final remaining = await repository.load();
      expect(
        remaining.recordings.map((row) => row.id),
        unorderedEquals([exclusive, shared, pending]),
      );
      final keptClip = remaining.recordings
          .singleWhere((row) => row.id == exclusive)
          .clips
          .single;
      expect(keptClip.id, oldClip.id);
      expect(keptClip.canAssociate, isTrue);
      expect(remaining.association(keptClip).status, HabitClipStatus.pending);
      expect(inbox.releases, isEmpty);
      expect(remaining.recordings.every((row) => row.hasOriginal), isTrue);
      expect(remaining.clipsFor('13800000003'), hasLength(1));
      expect(remaining.clipsFor(updated.phone), isEmpty);
      expect(adapter.deleted, 1);
    },
  );

  test(
    'unfinished old profile cleanup is canceled even if refresh fails',
    () async {
      final adapter = _ProfileFixture();
      addTearDown(adapter.close);
      final inbox = _StorageInbox();
      final repository = adapter.open(inbox);
      addTearDown(repository.close);
      final folder = await Directory.systemTemp.createTemp('habit-profile-');
      addTearDown(() => folder.delete(recursive: true));
      final id = await inbox.add(
        folder,
        adapter,
        ageInDays: 2,
        statuses: ['unassigned'],
      );
      inbox.state[id]['pendingProfileRemoval'] = true;
      final sourceId = inbox.sourceId(id);
      adapter.unavailable.add(sourceId);
      expect((await repository.load()).recordings.single.id, id);

      await repository.advance(poll: false, publish: () async {});
      expect(inbox.state[id].containsKey('pendingProfileRemoval'), isFalse);
      expect((await repository.load()).recordings.single.hasOriginal, isTrue);
      adapter.unavailable.remove(sourceId);
      await repository.advance(
        poll: false,
        reconcile: true,
        publish: () async {},
      );
      final library = await repository.load();
      expect(
        library.association(library.recordings.single.clips.single).status,
        HabitClipStatus.pending,
      );
      expect(inbox.releases, isEmpty);
    },
  );

  test('profile deletion survives a failed source refresh', () async {
    final adapter = _ProfileFixture();
    addTearDown(adapter.close);
    final inbox = _StorageInbox();
    final repository = adapter.open(inbox);
    addTearDown(repository.close);
    final folder = await Directory.systemTemp.createTemp('habit-profile-');
    addTearDown(() => folder.delete(recursive: true));
    final id = await inbox.add(
      folder,
      adapter,
      ageInDays: 2,
      statuses: ['ready'],
    );
    final sourceId = inbox.sourceId(id);
    adapter.unavailable.add(sourceId);
    await repository.deleteProfile(const HabitContact('陈悦', '13800000001'));
    expect(adapter.deleted, 1);
    final retained = (await repository.load()).recordings.single;
    expect(retained.id, id);
    expect(retained.hasOriginal, isTrue);
    expect(inbox.releases, isEmpty);

    adapter.unavailable.remove(sourceId);
    await repository.advance(
      poll: false,
      reconcile: true,
      publish: () async {},
    );
    final refreshed = await repository.load();
    final recording = refreshed.recordings.single;
    expect(recording.id, id);
    expect(recording.hasOriginal, isTrue);
    expect(
      refreshed.association(recording.clips.single).status,
      HabitClipStatus.pending,
    );
  });

  testWidgets(
    'profile and preview gate original examples by recording source',
    (tester) async {
      tester.view.physicalSize = const Size(450, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final adapter = _ProfileFixture()..exampleSource = 901;
      addTearDown(adapter.close);
      final repository = _ProfilePageRepository(adapter);
      addTearDown(repository.close);
      final preview = HabitRenderPreview();
      await preview.loadFonts(tester);
      final layout = ValueNotifier(const DouLayoutData());
      addTearDown(layout.dispose);
      const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var releases = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'playback' && call.arguments['op'] == 'release') {
          releases++;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final container = ProviderContainer(
        overrides: [
          habitOwnerProvider.overrideWithValue('fixture'),
          habitOwnerBindingProvider.overrideWith((_) async {}),
          habitRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: preview.key,
            child: MaterialApp(
              theme: ThemeData(
                fontFamily: preview.enabled ? 'HabitAuditText' : null,
              ),
              builder: (context, child) => ValueListenableBuilder(
                valueListenable: layout,
                builder: (_, data, _) =>
                    DouLayoutScope(data: data, child: child!),
              ),
              home: const HabitProfilePage(
                contact: HabitContact('陈悦', '13800000001'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('按之前约的时间见'), findsOneWidget);
      expect(find.byTooltip('听原话'), findsNothing);
      layout.value = const DouLayoutData(
        enabled: true,
        outerDisplay: true,
        barEdge: DouBarEdge.trailing,
      );
      await tester.pumpAndSettle();
      final previewAction = find.text('试听');
      await tester.ensureVisible(previewAction);
      await tester.pumpAndSettle();
      await tester.tap(previewAction);
      await tester.pumpAndSettle();
      expect(adapter.previews, greaterThan(0));
      expect(find.text('模仿语气'), findsOneWidget);
      expect(find.textContaining('使用的是快速克隆'), findsNothing);
      expect(find.textContaining('专业克隆声音'), findsNothing);
      expect(find.text('不模仿语气'), findsOneWidget);
      expect(find.byTooltip('播放「模仿语气」'), findsOneWidget);
      expect(find.byTooltip('播放「不模仿语气」'), findsOneWidget);
      expect(find.text('放这一版'), findsNothing);
      expect(find.text('对照：你本人的原话'), findsOneWidget);
      expect(find.text('听原话'), findsNothing);
      await preview.capture(tester, '1885-tones-no-watch-original');
      expect(adapter.previews, 1);

      const first = '你好，我们按原时间见面。';
      const replacement = '你好，我们改个时间再聊。';
      final failed = adapter.previewResponse = Completer<ResponseBody>();
      await tester.tap(find.text('换一句'));
      await tester.pumpAndSettle();
      expect(find.text(first), findsOneWidget);
      expect(find.byTooltip('播放「模仿语气」'), findsOneWidget);
      expect(find.byTooltip('播放「不模仿语气」'), findsOneWidget);
      failed.complete(ResponseBody.fromString('{"detail":"试听失败"}', 502));
      await tester.pumpAndSettle();
      expect(find.text('换一句失败，请重试'), findsOneWidget);
      expect(find.text(first), findsOneWidget);
      adapter.previewLine = replacement;
      await tester.tap(find.widgetWithText(TextButton, '重试'));
      await tester.pumpAndSettle();
      expect(find.text(replacement), findsOneWidget);
      expect(adapter.previews, 3);

      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(previewAction);
      await tester.pumpAndSettle();
      expect(find.text(replacement), findsOneWidget);
      expect(adapter.previews, 3);

      final sheet = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Material),
          )
          .first;
      final close = find.byTooltip('关闭');
      final closeInset =
          tester.getRect(sheet).right - tester.getRect(close).right;
      expect(closeInset, inInclusiveRange(16, 24));
      final card = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(HabitCard),
      );
      final next = find.text('换一句');
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
        final inset = edge == DouBarEdge.leading
            ? const FakeViewPadding(left: 80)
            : const FakeViewPadding(right: 80);
        tester.view.padding = inset;
        tester.view.viewPadding = inset;
        layout.value = DouLayoutData(
          enabled: true,
          outerDisplay: true,
          barEdge: edge,
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(sheet).left, 0);
        expect(tester.getRect(sheet).right, 450);
        expect(
          tester.getRect(sheet).right - tester.getRect(close).right,
          closeTo(closeInset, 1),
        );
        expect(tester.getRect(card.first).left, 16);
        expect(tester.getRect(card.first).right, 434);
        expect(tester.getCenter(next).dx, 225);

        tester.view.padding = FakeViewPadding.zero;
        tester.view.viewPadding = FakeViewPadding.zero;
        layout.value = DouLayoutData(
          enabled: true,
          innerDisplay: true,
          barEdge: edge,
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(sheet).left, edge == DouBarEdge.leading ? 72 : 0);
        expect(
          tester.getRect(sheet).right,
          edge == DouBarEdge.trailing ? 378 : 450,
        );
      }
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      layout.value = const DouLayoutData();
      await tester.pumpAndSettle();

      adapter.exampleSource = 900;
      await tester.runAsync(
        () => container.refresh(habitProfileProvider('13800000001').future),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('听原话'), findsOneWidget);
      await tester.ensureVisible(previewAction);
      await tester.pumpAndSettle();
      await tester.tap(previewAction);
      await tester.pumpAndSettle();
      final tunedAction = find.byTooltip('播放「模仿语气」');
      final plainAction = find.byTooltip('播放「不模仿语气」');
      expect(tunedAction, findsOneWidget);
      expect(plainAction, findsOneWidget);
      expect(
        tester.getCenter(tunedAction).dx,
        lessThan(tester.getCenter(plainAction).dx),
      );
      expect(find.text('听原话'), findsOneWidget);
      final clipResponse = adapter.clipResponse = Completer<ResponseBody>();
      await tester.tap(find.text('听原话'));
      await tester.pumpAndSettle();
      expect(adapter.clipRequests, 1);
      final before = releases;

      adapter.exampleOriginalRemoved = true;
      await tester.runAsync(
        () => container.refresh(habitRemoteRecordingProvider(900).future),
      );
      await tester.pumpAndSettle();
      expect(releases, before + 1);
      clipResponse.complete(
        ResponseBody.fromBytes(
          [1, 2, 3],
          200,
          headers: {
            Headers.contentTypeHeader: ['audio/wav'],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('录音播放失败，请重试'), findsNothing);
      expect(find.text('听原话'), findsNothing);
      expect(find.text('对照：你本人的原话'), findsOneWidget);
      expect(find.text('不模仿语气'), findsOneWidget);
    },
  );

  testWidgets(
    'server profile edit cancel, actual save, A/B gating and delete confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final preview = HabitRenderPreview();
      await preview.loadFonts(tester);
      final adapter = _ProfileFixture();
      addTearDown(adapter.close);
      final repository = _ProfilePageRepository(adapter);
      adapter.cloneType = null;
      addTearDown(repository.close);
      const channel = MethodChannel('com.chaken.phoneagent/watch-recordings');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            habitOwnerProvider.overrideWithValue('fixture'),
            habitOwnerBindingProvider.overrideWith((_) async {}),
            habitRepositoryProvider.overrideWithValue(repository),
          ],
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
              home: const HabitProfilePage(
                contact: HabitContact('陈悦', '13800000001'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('编辑'), findsOneWidget);
      expect(find.text('138 0000 0001'), findsOneWidget);
      expect(find.text('常用语气'), findsOneWidget);
      expect(find.text('试听'), findsOneWidget);
      await preview.capture(tester, '1885-server-profile');
      await tester.tap(find.byTooltip('编辑'));
      await tester.pumpAndSettle();
      expect(find.text('改说话习惯'), findsOneWidget);
      final cancel = find.byTooltip('取消');
      final save = find.widgetWithText(FilledButton, '保存');
      expect(
        find.descendant(of: cancel, matching: find.byIcon(Icons.close)),
        findsOneWidget,
      );
      expect(find.text('取消'), findsNothing);
      expect(
        tester.getCenter(cancel).dx,
        greaterThan(tester.getCenter(save).dx),
      );
      final saveStyle = tester.widget<FilledButton>(save).style!;
      expect(saveStyle.shape!.resolve({}), isA<StadiumBorder>());
      expect(saveStyle.backgroundColor!.resolve({}), const Color(0xFF1473FF));
      expect(saveStyle.foregroundColor!.resolve({}), Colors.white);
      final name = find.byKey(const ValueKey('称呼'));
      expect(tester.widget<TextField>(name).controller!.text, '陈悦');
      await preview.capture(tester, '1885-server-profile-edit');
      await tester.enterText(name, '放弃修改');
      final vertical = find.descendant(
        of: find.byType(ListView),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      final compare = find.text('按这几个试听');
      Future<void> openCompare({bool wait = true}) async {
        await tester.scrollUntilVisible(
          compare,
          350,
          scrollable: vertical.first,
        );
        final previousRequests = adapter.previews;
        await tester.tap(compare);
        if (wait) {
          await tester.pumpAndSettle();
        } else {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          // Wait for the clone check and the request, leaving its reply pending.
          for (
            var frame = 0;
            frame < 10 && adapter.previews == previousRequests;
            frame++
          ) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        }
      }

      Future<void> closeCompare() async {
        await tester.tap(find.byTooltip('关闭'));
        await tester.pumpAndSettle();
      }

      await openCompare();
      expect(find.text('先克隆你的声音'), findsOneWidget);
      await preview.capture(tester, 'drama-preview-no-clone');
      expect(find.text('去克隆声音'), findsOneWidget);
      expect(adapter.previews, 0);
      await closeCompare();

      adapter.cloneType = 'QUICK';
      await openCompare();
      expect(find.text('当前使用的是快速克隆声音，完成专业克隆后，说话效果会更自然。'), findsOneWidget);
      expect(find.text('模仿语气'), findsOneWidget);
      expect(find.text('不模仿语气'), findsOneWidget);
      expect(find.text('对照：你本人的原话'), findsOneWidget);
      expect(find.text('“按之前约的时间见。”'), findsOneWidget);
      expect(adapter.previews, 1);
      expect(adapter.edits, 0);
      await preview.capture(tester, '1885-server-profile-preview');
      expect(adapter.lastPreviewDraft, {
        'tags': [
          {'text': '平稳、放慢', 'when': '回应对方'},
        ],
      });
      await closeCompare();
      await openCompare();
      expect(adapter.previews, 1);
      expect(find.byTooltip('播放「模仿语气」'), findsOneWidget);
      expect(find.byTooltip('播放「不模仿语气」'), findsOneWidget);
      await closeCompare();

      final description = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == '什么时候会用这种语气',
      );
      await tester.enterText(description, '  回应对方  ');
      await openCompare();
      expect(adapter.previews, 1);
      await closeCompare();

      await tester.enterText(description, '等对方确认时');
      expect(tester.widget<TextField>(description).controller!.text, '等对方确认时');
      await tester.pump();
      final failure = adapter.previewResponse = Completer<ResponseBody>();
      await openCompare(wait: false);
      expect(adapter.previews, 2);
      expect(adapter.lastPreviewDraft, {
        'tags': [
          {'text': '平稳、放慢', 'when': '等对方确认时'},
        ],
      });
      failure.complete(ResponseBody.fromString('{"detail":"试听失败"}', 502));
      await tester.pumpAndSettle();
      expect(find.text('试听暂不可用，点此重试'), findsOneWidget);
      await tester.tap(find.text('试听暂不可用，点此重试'));
      await tester.pumpAndSettle();
      expect(adapter.previews, 3);

      final refreshFailure = adapter.previewResponse =
          Completer<ResponseBody>();
      await tester.tap(find.text('换一句'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('播放「模仿语气」'), findsOneWidget);
      expect(find.byTooltip('播放「不模仿语气」'), findsOneWidget);
      refreshFailure.complete(
        ResponseBody.fromString('{"detail":"试听失败"}', 502),
      );
      await tester.pumpAndSettle();
      expect(find.text('换一句失败，请重试'), findsOneWidget);
      adapter.previewLine = '你好，我们改天再细聊。';
      await tester.tap(find.widgetWithText(TextButton, '重试'));
      await tester.pumpAndSettle();
      expect(find.text(adapter.previewLine), findsOneWidget);
      expect(adapter.previews, 5);
      await closeCompare();

      await tester.enterText(description, '回应对方');
      final abandoned = adapter.previewResponse = Completer<ResponseBody>();
      await openCompare(wait: false);
      expect(adapter.previews, 6);
      // The spinner would keep pumpAndSettle running until the sheet is gone.
      await closeCompare();
      await tester.tap(find.byTooltip('取消'));
      await tester.pumpAndSettle();
      abandoned.complete(
        ResponseBody.fromString(
          jsonEncode({
            'text': '迟到回包',
            'assetVersion': adapter.assetVersion,
            'clips': [
              {'kind': 'tuned', 'mime': 'audio/mpeg', 'audio': 'AA=='},
              {'kind': 'plain', 'mime': 'audio/mpeg', 'audio': 'AA=='},
            ],
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(adapter.edits, 0);

      adapter.previewLine = '你好，这是已保存档案的试听。';
      final savedPreview = find.text('试听');
      await tester.ensureVisible(savedPreview);
      await tester.tap(savedPreview);
      await tester.pumpAndSettle();
      expect(adapter.previews, 7);
      expect(adapter.lastPreviewDraft, isNull);
      expect(find.text(adapter.previewLine), findsOneWidget);
      final deleted = adapter.previewResponse = Completer<ResponseBody>();
      await tester.tap(find.text('换一句'));
      await tester.pumpAndSettle();
      adapter.cloneType = null;
      deleted.complete(
        ResponseBody.fromString(
          '{"code":"HABIT_PREVIEW_CLONE_REQUIRED","detail":"需要克隆"}',
          409,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('先克隆你的声音'), findsOneWidget);
      expect(find.text('模仿语气'), findsNothing);
      expect(adapter.previews, 8);
      await closeCompare();
      adapter.cloneType = 'PROFESSIONAL';
      adapter.assetVersion = 'fixture-professional-version';

      adapter.previewLine = '你好，重新编辑后的试听。';
      await tester.tap(find.byTooltip('编辑'));
      await tester.pumpAndSettle();
      await openCompare();
      expect(adapter.previews, 9);
      expect(find.text(adapter.previewLine), findsOneWidget);
      expect(find.text('去做专业克隆'), findsNothing);
      await closeCompare();

      await tester.scrollUntilVisible(name, -350, scrollable: vertical.first);
      await tester.enterText(name, '悦悦');
      await tester.enterText(find.byKey(const ValueKey('关系')), '');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(adapter.edits, 1);
      expect(adapter.lastDraft, {
        'phone': '13800000001',
        'name': '悦悦',
        'traits': [
          {'key': 'relationship', 'text': ''},
        ],
      });
      tester.state<ScrollableState>(vertical.first).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('悦悦'), findsNWidgets(2));
      await tester.scrollUntilVisible(
        find.text('需要确认.wav'),
        300,
        scrollable: vertical.first,
      );
      await tester.pumpAndSettle();
      expect(find.text('更正说话人'), findsOneWidget);
      await tester.tap(find.text('更正说话人'));
      await tester.pumpAndSettle();
      expect(find.text('哪位是你？'), findsOneWidget);
      expect(find.text('是我'), findsNWidgets(2));
      await tester.tap(find.text('是我').last);
      await tester.pumpAndSettle();
      expect(adapter.selectedSpeaker, 'B');
      expect(find.text('哪位是你？'), findsNothing);
      expect(find.text('录音转写'), findsOneWidget);
      expect(find.text('情绪时间轴'), findsOneWidget);
      expect(find.text('提取出的你的语气'), findsOneWidget);
      expect(find.text('平稳'), findsOneWidget);
      expect(find.text('逐句转写 · 点一句听原声'), findsOneWidget);
      expect(find.text('录音片段'), findsNothing);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      final clear = find.text('删掉这个人的说话习惯');
      await tester.scrollUntilVisible(clear, 250, scrollable: vertical.first);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('删掉这个人的说话习惯？'), findsOneWidget);
      expect(find.text('学到的几项和导入的录音都会删掉，助理以后打给他就不按这些说了。'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(adapter.deleted, 0);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删掉'));
      await tester.pumpAndSettle();
      expect(adapter.deleted, 1);
    },
  );
}

class _ProfilePageRepository extends ServerHabitRepository {
  _ProfilePageRepository(_ProfileFixture fixture, {this.screen})
    : super(
        _StorageInbox(),
        ApiHabitRecordings(fixture.account),
        fixture.blobs,
      );
  final _ScreenFixture? screen;

  @override
  Stream<void> get watchArrivals =>
      screen?.watchArrivals ?? const Stream.empty();

  @override
  Future<HabitLibrary> load() => screen?.load() ?? super.load();
}

class _ProfileFixture extends _StorageFixture {
  String contactsPhone = '13800000001';
  String name = '陈悦';
  int edits = 0, deleted = 0;
  int previews = 0;
  String? cloneType = 'PROFESSIONAL';
  String assetVersion = 'fixture-clone-version';
  String previewLine = '你好，我们按原时间见面。';
  Completer<ResponseBody>? previewResponse;
  int? exampleSource;
  bool exampleOriginalRemoved = false;
  Completer<ResponseBody>? clipResponse;
  int clipRequests = 0;
  String? selectedSpeaker;
  Map? lastDraft, lastPreviewDraft;

  Map<String, dynamic> get profile => {
    'phone': contactsPhone,
    'name': name,
    'summary': '朋友，随和、简短',
    'traits': [
      {'key': 'relationship', 'text': '朋友'},
    ],
    'tone': {
      'lines': 3,
      'level': 0.61,
      'moods': [
        {'label': '平稳', 'share': 1},
      ],
      'tags': [
        {
          'text': '平稳、放慢',
          'when': '回应对方',
          'share': 1,
          'example': {
            'text': '按之前约的时间见。',
            if (exampleSource != null) ...{
              'recording_id': exampleSource,
              'start_s': 0,
              'end_s': 1,
            },
          },
        },
      ],
    },
    'recordings': [
      for (final source in sources.values)
        for (final part in (source['parts'] as List).whereType<Map>())
          if (part['phone'] == contactsPhone)
            {'id': part['id'], 'status': part['status']},
      {
        'id': 900,
        'file_name': '需要确认.wav',
        'status': selectedSpeaker == null ? 'needs_speaker' : 'processing',
        'duration_s': 14,
        'created_at': 1795500000,
      },
      {
        'id': 901,
        'file_name': 'Apple Watch.wav',
        'status': 'ready',
        'duration_s': 15,
        'created_at': 1795500000,
      },
    ],
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    final segments = options.uri.pathSegments;
    if (segments.contains('recording-sources')) {
      return super.fetch(options, stream, cancel);
    }
    final method = options.method;
    final key = segments.last;
    Object? output;
    if (key == 'habits' && method == 'GET') {
      output = {
        'contacts': [
          if (deleted == 0)
            {
              'phone': contactsPhone,
              'name': name,
              'summary': '朋友，随和、简短',
              'recordings': 2,
            },
        ],
      };
    } else if (segments.contains('recordings')) {
      if (key == 'clip' && clipResponse != null) {
        clipRequests++;
        return clipResponse!.future;
      }
      if (key == 'speaker') {
        selectedSpeaker =
            (jsonDecode(options.data as String) as Map)['me'] as String;
      }
      final id = int.parse(
        key == 'speaker' ? segments[segments.length - 2] : key,
      );
      output = {
        'id': id,
        'phone': contactsPhone,
        'file_name': '需要确认.wav',
        'status': selectedSpeaker == null ? 'needs_speaker' : 'processing',
        if (id == 901) 'segment': {'startMs': 0},
        if (id == exampleSource && exampleOriginalRemoved)
          'original_removed': true,
        'lines': [
          {
            'who': selectedSpeaker == null ? 'A' : 'them',
            'text': '说话人 A 样例',
            'start_s': 0,
            'end_s': 1,
          },
          {
            'who': selectedSpeaker == null ? 'B' : 'me',
            'text': '说话人 B 样例',
            'start_s': 3,
            'end_s': 4,
            'tone': {'label': '平稳', 'level': 0.35},
          },
          if (selectedSpeaker != null)
            {
              'who': 'me',
              'text': '这句话带有明显语气。',
              'start_s': 4,
              'end_s': 6,
              'tone': {'label': '急', 'level': 0.65},
            },
        ],
      };
    } else if (method == 'GET' && key == 'preview-eligibility') {
      output = {
        'status': cloneType == null ? 'CLONE_REQUIRED' : 'READY',
        'modelId': 'drama-fixture',
        if (cloneType != null) 'cloneType': cloneType,
        if (cloneType != null) 'assetVersion': assetVersion,
      };
    } else if (method == 'POST' && key == 'preview') {
      previews++;
      final payload = options.data;
      final request = jsonDecode(payload as String) as Map;
      expect(request['assetVersion'], assetVersion);
      lastPreviewDraft = request.containsKey('tags')
          ? {'tags': request['tags']}
          : null;
      if (previewResponse case final pending?) {
        previewResponse = null;
        return pending.future;
      }
      output = {
        'text': previewLine,
        'assetVersion': assetVersion,
        'clips': [
          {'kind': 'tuned', 'mime': 'audio/mpeg', 'audio': 'AA=='},
          {'kind': 'plain', 'mime': 'audio/mpeg', 'audio': 'AA=='},
        ],
      };
    } else if (method == 'PUT') {
      expect(key == 'habits' || key == contactsPhone, isTrue);
      edits++;
      final draft = jsonDecode(options.data as String) as Map;
      lastDraft = draft;
      final previous = contactsPhone;
      contactsPhone = draft['phone'] as String? ?? contactsPhone;
      name = draft['name'] as String;
      for (final source in sources.values) {
        for (final part in (source['parts'] as List).whereType<Map>()) {
          if (part['phone'] != previous) continue;
          part['phone'] = contactsPhone;
          part['name'] = name;
        }
      }
      output = profile;
    } else if (method == 'DELETE') {
      expect(key, contactsPhone);
      deleted++;
      for (final source in sources.values) {
        for (final part in (source['parts'] as List).whereType<Map>()) {
          if (part['phone'] != contactsPhone) continue;
          part['phone'] = null;
          part['name'] = null;
          part['version'] = (part['version'] as int) + 1;
          part['status'] = 'unassigned';
        }
      }
      return ResponseBody.fromString('', 204);
    } else {
      output = profile;
    }
    return ResponseBody.fromString(
      jsonEncode(output),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}
