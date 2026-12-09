import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/dou/dou_modal_region.dart';
import 'package:phone_agent/core/design/dou/dou_page_layout.dart';
import 'package:phone_agent/features/call_models/presentation/widgets/voice_sheet_frame.dart';
import 'package:phone_agent/features/conversation/domain/conversation_messages.dart';
import 'package:phone_agent/features/conversation/domain/receipts/call_receipt.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/conversation_message_dock.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/conversation_message_tile.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_conversation_timeline.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/clone_enrollment_steps.dart';

import 'package:phone_agent/features/feedback/domain/call_evaluation.dart';
import 'package:phone_agent/features/feedback/presentation/controller/call_evaluation_controller.dart';
import 'package:phone_agent/features/feedback/presentation/widgets/call_evaluation_card.dart';

import 'package:phone_agent/features/contacts/domain/contact_records.dart';
import 'package:phone_agent/features/contacts/presentation/controller/contacts_controller.dart';
import 'package:phone_agent/features/contacts/presentation/pages/contacts_page.dart';

import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:phone_agent/core/design/native_page_header.dart';

void main() {
  testWidgets('a pushed page keeps one working back as the live status bar moves and fills the rail', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 520);
    addTearDown(tester.view.reset);
    final data = ValueNotifier(const DouLayoutData(enabled: true));
    addTearDown(data.dispose);
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => ValueListenableBuilder(
        valueListenable: data,
        child: child,
        builder: (_, value, child) => DouLayoutScope(data: value, child: child!),
      ),
      home: Builder(builder: (context) => TextButton(
        onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
          builder: (_) => const NativePageBackground(child: Scaffold(
            appBar: NativePageAppBar(title: '声音设置', textScaler: TextScaler.noScaling),
          )),
        )),
        child: const Text('模型'),
      )),
    ));
    await tester.tap(find.text('模型'));
    await tester.pumpAndSettle();
    for (final (edge, h) in [(DouBarEdge.trailing, 90.0), (DouBarEdge.leading, 180.0), (DouBarEdge.leading, 520.0)]) {
      final x = edge == DouBarEdge.leading ? 0.0 : 888.0;
      final block = Rect.fromLTWH(x, 0, 72, h);
      data.value = DouLayoutData(enabled: true, barEdge: edge, regions: [
        DouReservedRegion(id: 'scene-status-bar', kind: DouRegionKind.occlusion, rect: block),
      ]);
      await tester.pumpAndSettle();
      final back = find.byTooltip('返回').hitTestable();
      expect(back, findsOneWidget);
      expect(tester.getRect(back).overlaps(block), isFalse);
      if (h < 520) {
        expect(tester.getRect(back).top, greaterThanOrEqualTo(h));
        expect(tester.getCenter(back).dx < 480, edge == DouBarEdge.leading);
      }
    }
    for (final (edge, islandY) in [
      (DouBarEdge.leading, 25.0),
      (DouBarEdge.trailing, 220.0),
    ]) {
      final x = edge == DouBarEdge.leading ? 0.0 : 888.0;
      data.value = DouLayoutData(
        enabled: true,
        innerDisplay: true,
        barEdge: edge,
        regions: [
          DouReservedRegion(id: 'region-0', kind: DouRegionKind.occlusion,
            rect: Rect.fromLTWH(x, islandY, 72, 42)),
          DouReservedRegion(id: 'scene-status-bar', kind: DouRegionKind.occlusion,
            rect: Rect.fromLTWH(x, 0, 72, 30)),
        ],
      );
      await tester.pumpAndSettle();
      final back = find.byTooltip('返回').hitTestable();
      expect(back, findsOneWidget);
      final target = tester.getRect(back);
      expect(target.top, greaterThanOrEqualTo(30));
      expect(target.overlaps(Rect.fromLTWH(x, islandY, 72, 42)), isFalse);
      if (islandY == 25) {
        expect(target.top, inInclusiveRange(islandY + 42, islandY + 64));
      } else {
        expect(target.bottom, lessThanOrEqualTo(islandY));
      }
      expect(tester.getCenter(back).dx < 480, edge == DouBarEdge.leading);
    }
    await tester.tap(find.byTooltip('返回').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('模型'), findsOneWidget);
  });

  for (final (edge, width, statusBottom, systemTop, accessory) in [
    (DouBarEdge.leading, 960.0, 280.0, 0.0, true),
    (DouBarEdge.trailing, 960.0, 280.0, 0.0, true),
    (DouBarEdge.leading, 480.0, 280.0, 0.0, true),
    (DouBarEdge.trailing, 480.0, 280.0, 0.0, true),
    (DouBarEdge.trailing, 960.0, 8.0, 0.0, true),
    (DouBarEdge.trailing, 960.0, 8.0, 24.0, true),
    (DouBarEdge.leading, 960.0, 280.0, 0.0, false),
    (DouBarEdge.trailing, 960.0, 8.0, 24.0, false),
  ]) {
    testWidgets('shared rail pops a real iOS route on $edge at width $width '
        'with status height $statusBottom and safe top $systemTop (accessory: $accessory)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(720, 960);
      addTearDown(tester.view.reset);
      final data = ValueNotifier(const DouLayoutData(enabled: true));
      addTearDown(data.dispose);
      const open = Key('open-real-route');
      var popRequests = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          builder: (_, child) => ValueListenableBuilder(
            valueListenable: data,
            child: child,
            builder: (_, value, child) =>
                DouLayoutScope(data: value, child: child!),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: open,
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (context) => NativePageBackground(
                      child: Scaffold(
                        appBar: NativePageAppBar(
                          title: '横向回归子页',
                          textScaler: TextScaler.noScaling,
                          onBack: () {
                            popRequests++;
                            Navigator.maybePop(context);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('打开回归子页'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(open));
      await tester.pumpAndSettle();
      tester.view.physicalSize = Size(width, 675);
      tester.view.padding = FakeViewPadding(top: systemTop);
      tester.view.viewPadding = FakeViewPadding(top: systemTop);
      final railLeft = edge == DouBarEdge.leading ? 0.0 : width - 72;
      data.value = DouLayoutData(
        enabled: true,
        barEdge: edge,
        systemInsets: edge == DouBarEdge.leading
            ? const EdgeInsets.only(left: 84)
            : const EdgeInsets.only(right: 84),
        regions: [
          DouReservedRegion(
            id: 'system-status',
            kind: DouRegionKind.occlusion,
            rect: Rect.fromLTWH(railLeft, 0, 72, statusBottom),
          ),
          if (accessory)
            DouReservedRegion(
              id: 'system-accessory',
              kind: DouRegionKind.occlusion,
              rect: Rect.fromLTWH(railLeft, 280, 72, 76),
            ),
        ],
      );
      await tester.pumpAndSettle();
      final railBack = find.descendant(
        of: find.byKey(const ValueKey('dou-page-action-scroll')),
        matching: find.byTooltip('返回'),
      );
      expect(railBack.hitTestable(), findsOneWidget);
      final backBounds = tester.getRect(railBack);
      // A separated accessory pushes the back down only if it no longer fits above.
      final firstClearY = accessory && statusBottom == 280
          ? 356.0
          : (systemTop > statusBottom ? systemTop : statusBottom);
      expect(backBounds.top, firstClearY + 12);
      if (accessory) {
        expect(backBounds.overlaps(Rect.fromLTWH(railLeft, 280, 72, 76)), isFalse);
      }
      expect(backBounds.size, const Size(48, 48));
      final rail = tester.getRect(
        find.byKey(const ValueKey('dou-page-action-scroll')),
      );
      expect(rail.width, 84);
      expect(
        edge == DouBarEdge.leading ? rail.left : rail.right,
        edge == DouBarEdge.leading ? 0 : width,
      );
      expect(
        tester.getCenter(railBack).dx < width / 2,
        edge == DouBarEdge.leading,
      );
      await tester.tap(railBack);
      await tester.pumpAndSettle();
      expect(popRequests, 1);
      expect(find.text('横向回归子页'), findsNothing);
      expect(find.byKey(open).hitTestable(), findsOneWidget);
    });
  }

  for (final (size, edge, divided) in [
    (const Size(430, 626), DouBarEdge.trailing, false),
    (const Size(960, 675), DouBarEdge.trailing, false),
    (const Size(720, 960), DouBarEdge.unspecified, false),
    (const Size(480, 675), DouBarEdge.leading, false),
    (const Size(480, 675), DouBarEdge.trailing, false),
    (const Size(680, 430), DouBarEdge.trailing, false),
    (const Size(720, 960), DouBarEdge.unspecified, true),
  ]) {
    testWidgets('contacts top and pane gutters $size $edge folded=$divided', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      const contact = ContactRecord(
        name: '合成联系人',
        phone: '13800138000',
        systemDialPhone: '13800138000',
      );
      final data = DouLayoutData(
        enabled: true,
        barEdge: edge,
        regions: divided
            ? const [
                DouReservedRegion(
                  id: 'horizontal-fold',
                  kind: DouRegionKind.division,
                  rect: Rect.fromLTWH(0, 290, 720, 40),
                ),
              ]
            : const [],
      );
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: DouLayoutScope(
            data: data,
            child: DouPageLayout(
              navigation: const SizedBox(height: 48),
              child: ContactsPage(
                state: const ContactsState(
                  contacts: [contact],
                  access: ContactAccess.authorized,
                ),
                onRefresh: () async {},
                onRequestPermission: () {},
                onOpen: (_) => opened++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = tester.getRect(find.text('联系人'));
      expect(title.top, greaterThanOrEqualTo(divided ? 330 : 24));
      final row = find.byKey(ValueKey('contact-row-合成联系人-${contact.key}'));
      final bounds = tester.getRect(row);
      final metrics = DouLayoutMetrics.from(data, size);
      final rail = metrics.sideRail
          ? metrics.railWidth(TextScaler.noScaling)
          : 0;
      expect(
        bounds.left,
        closeTo(16 + (edge == DouBarEdge.leading ? rail : 0), 1),
      );
      expect(
        size.width - bounds.right,
        closeTo(16 + (edge == DouBarEdge.leading ? 0 : rail), 1),
      );
      await tester.tap(row);
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'DOU content clears window corners and consumes native top once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 675);
      addTearDown(tester.view.reset);
      const marker = Key('first-page-control');
      for (final (enabled, platformTop, flutterTop, expected) in [
        (true, 0.0, 0.0, 24.0),
        (true, 44.0, 0.0, 44.0),
        (true, 44.0, 44.0, 44.0),
        (false, 0.0, 0.0, 0.0),
      ]) {
        tester.view.padding = FakeViewPadding(top: flutterTop);
        tester.view.viewPadding = FakeViewPadding(top: flutterTop);
        await tester.pumpWidget(
          MaterialApp(
            home: DouLayoutScope(
              data: DouLayoutData(
                enabled: enabled,
                systemInsets: EdgeInsets.only(top: platformTop),
              ),
              child: const DouPageLayout(
                child: SafeArea(
                  child: Column(children: [SizedBox(key: marker, height: 12)]),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.byKey(marker)).dy, expected);
      }
    },
  );

  testWidgets('lower page pane starts at its own top edge', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(720, 960);
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.reset);
    const marker = Key('lower-pane-first-content');
    await tester.pumpWidget(
      const MaterialApp(
        home: DouLayoutScope(
          data: DouLayoutData(
            enabled: true,
            regions: [
              DouReservedRegion(
                id: 'horizontal-fold',
                kind: DouRegionKind.division,
                rect: Rect.fromLTWH(0, 310, 720, 40),
              ),
            ],
          ),
          child: DouPageLayout(
            child: SafeArea(
              child: Column(children: [SizedBox(key: marker, height: 12)]),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(marker)).dy, 350);
  });

  testWidgets(
    'upper pane sheet does not inherit keyboard space from lower display',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(720, 960);
      addTearDown(tester.view.reset);
      const marker = Key('sheet-pane-insets');
      await tester.pumpWidget(
        MaterialApp(
          home: DouLayoutScope(
            data: const DouLayoutData(
              enabled: true,
              regions: [
                DouReservedRegion(
                  id: 'horizontal-fold',
                  kind: DouRegionKind.division,
                  rect: Rect.fromLTWH(0, 520, 720, 40),
                ),
              ],
            ),
            child: Builder(
              builder: (context) {
                final media = MediaQuery.of(context);
                return MediaQuery(
                  data: media.copyWith(
                    viewInsets: const EdgeInsets.only(bottom: 240),
                    viewPadding: const EdgeInsets.only(bottom: 34),
                  ),
                  child: DouModalRegion(
                    builder: (context) => Text(
                      '${MediaQuery.viewInsetsOf(context).bottom} / ${MediaQuery.viewPaddingOf(context).bottom}',
                      key: marker,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(marker)).data, '0.0 / 0.0');
      expect(tester.getRect(find.byKey(marker)).bottom, lessThanOrEqualTo(520));
    },
  );

  testWidgets('DOU independent evaluation fits both dock sides', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    const model = '合成的长名称翻译模型用于验证评价气泡';
    CallRating? rating;
    await tester.pumpWidget(
      MaterialApp(
        home: DouLayoutScope(
          data: const DouLayoutData(enabled: true),
          child: Scaffold(
            body: ConversationMessageDock(
              message: const ConversationMessage(
                id: 'evaluation',
                role: MessageRole.assistant,
                text: '合成消息',
              ),
              splitParts: true,
              child: ConversationMessagePart(
                part: 'model-evaluation',
                width: CallEvaluationCard.douWidth,
                child: CallEvaluationCard(
                  state: const CallEvaluationState(
                    evaluation: CallEvaluation(
                      target: FeedbackTarget(FeedbackTargetKind.call, 'call'),
                      modelName: model,
                    ),
                  ),
                  onRate: (value) => rating = value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final card = find.byKey(const ValueKey('call-evaluation-surface'));
    expect(tester.getSize(card).width, CallEvaluationCard.douWidth);
    await tester.drag(find.text(model), const Offset(480, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(card).right, closeTo(960, 1));
    await tester.tap(find.bySemanticsLabel('好评'));
    expect(rating, CallRating.good);
    tester.view.physicalSize = const Size(430, 626);
    await tester.pumpAndSettle();
    expect(tester.getSize(card).width, CallEvaluationCard.douWidth);
    expect(tester.takeException(), isNull);
  });

  testWidgets('receipt transcript moves independently of its result card', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    final message = ConversationMessage(
      id: 'receipt',
      role: MessageRole.assistant,
      text: '',
      receipt: CallReceipt(
        attemptId: 'attempt',
        status: 'COMPLETED',
        metadata: const {'agentOutcome': 'SUCCESS'},
        transcript: 'AI：合成转写\n对方：合成回答',
        fields: const [ReceiptField('field', '字段', '合成结果正文')],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DouLayoutScope(
          data: const DouLayoutData(enabled: true),
          child: Scaffold(
            body: SingleChildScrollView(
              child: ConversationMessageDock(
                message: message,
                splitParts: true,
                child: ConversationMessageTile(
                  message: message,
                  optionsEnabled: false,
                  onChoose: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final result = tester.getRect(find.text('合成结果正文'));
    await tester.drag(find.text('通话转写'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('通话转写')).left, greaterThan(500));
    expect(tester.getRect(find.text('合成结果正文')), result);
  });
  for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
    testWidgets(
      'sheet surface has equal inner margins on $edge and retains edit state',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(960, 675);
        addTearDown(tester.view.reset);
        final controller = TextEditingController(text: '合成草稿');
        addTearDown(controller.dispose);
        final data = DouLayoutData(
          enabled: true,
          barEdge: edge,
          systemInsets: edge == DouBarEdge.leading
              ? const EdgeInsets.only(left: 84)
              : const EdgeInsets.only(right: 84),
        );
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => DouLayoutScope(
              data: data,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: data.systemInsets,
                  viewPadding: data.systemInsets,
                ),
                child: child!,
              ),
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showDouModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    constraints: const BoxConstraints(maxWidth: 420),
                    builder: (_) => VoiceSheetFrame(
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 24,
                          ),
                          child: TextField(
                            key: const Key('sheet-editor'),
                            controller: controller,
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('打开面板'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('打开面板'));
        await tester.pumpAndSettle();
        void check() {
          final surface = tester.getRect(
            find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(Material),
                )
                .first,
          );
          final content = tester.getRect(find.byKey(const Key('sheet-editor')));
          expect(surface.width, closeTo(420, .1));
          expect(content.left - surface.left, closeTo(20, .1));
          expect(surface.right - content.right, closeTo(20, .1));
          if (edge == DouBarEdge.leading) {
            expect(surface.left, greaterThanOrEqualTo(84));
          } else {
            expect(
              surface.right,
              lessThanOrEqualTo(tester.view.physicalSize.width - 84),
            );
          }
        }

        check();
        final editor = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        tester.view.physicalSize = const Size(680, 430);
        await tester.pumpAndSettle();
        check();
        expect(
          tester.state<EditableTextState>(find.byType(EditableText)),
          same(editor),
        );
        expect(controller.text, '合成草稿');
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('apology prompt moves alone without moving its option bubble', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    const message = ConversationMessage(
      id: 'local:apology:single',
      role: MessageRole.assistant,
      text: '独立提示气泡',
      options: [ConversationOption('原有选项', '')],
    );
    var choices = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DouLayoutScope(
          data: const DouLayoutData(enabled: true),
          child: Scaffold(
            body: SingleChildScrollView(
              child: ConversationMessageDock(
                message: message,
                splitParts: true,
                child: ConversationMessageTile(
                  message: message,
                  optionsEnabled: true,
                  onChoose: (_) => choices++,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final options = tester.getRect(find.text('原有选项'));
    await tester.drag(find.text('独立提示气泡'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('独立提示气泡')).left, greaterThan(500));
    expect(tester.getRect(find.text('原有选项')), options);
    expect(choices, 0);
    await tester.tap(find.text('原有选项'));
    expect(choices, 1);
  });

  testWidgets(
    'DOU timeline fills its real viewport and retains both scroll ends',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 675);
      addTearDown(tester.view.reset);
      final rows = List.generate(
        30,
        (i) => SizedBox(height: 60, child: Text('气泡$i')),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: DouLayoutScope(
            data: const DouLayoutData(enabled: true),
            child: Scaffold(
              body: Column(
                children: [
                  const SizedBox(height: 100),
                  Expanded(
                    child: NativeConversationTimeline(
                      reverse: true,
                      children: rows.reversed.toList(),
                    ),
                  ),
                  const SizedBox(height: 130),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('conversation-timeline'));
      expect(tester.getRect(list), const Rect.fromLTWH(0, 100, 960, 445));
      await tester.drag(list, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('气泡0').hitTestable(), findsOneWidget);
      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('气泡29').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'locked clone identity explanation survives DOU layout and preview marker',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(680, 430);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: DouLayoutScope(
            data: const DouLayoutData(enabled: true),
            child: Scaffold(
              body: SingleChildScrollView(
                child: CloneIdentityStep(
                  busy: false,
                  verifiedName: '合成已认证',
                  preview: true,
                  onSubmit: (_, __) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('认证姓名已锁定，请重新输入本人身份证号继续认证'), findsOneWidget);
    },
  );
}
