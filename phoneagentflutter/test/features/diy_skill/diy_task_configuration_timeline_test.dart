import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/conversation/domain/conversation_messages.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_conversation_timeline.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_task_configuration_card.dart';

void main() {
  testWidgets('DIY configuration follows local and committed opening', (
    tester,
  ) async {
    const session = 'diy-synthetic';
    const openingText = '这次要联系谁？';
    const localEntry = ConversationEntry(
      sessionId: session,
      title: '预约服务',
      opening: openingText,
    );
    const restoreEntry = ConversationEntry(
      sessionId: session,
      title: '预约服务',
      restore: true,
    );
    const opening = ConversationMessage(
      id: 'committed-opening',
      role: MessageRole.assistant,
      commandId: 'initial-opening:$session',
      text: openingText,
    );
    const user = ConversationMessage(
      id: 'first-user',
      role: MessageRole.user,
      text: '请预约明天的服务',
    );
    const cardKey = ValueKey('test-skill-configuration');

    Future<List<Object?>> timeline(ConversationState state) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationPage(
              state: state,
              modelName: '测试模型',
              onClose: () {},
              onToggle: () {},
              onSend: (_) => false,
              onChoose: (_, _) => false,
              onRetry: () {},
              onNotice: (_) {},
              onModels: () {},
              skillConfiguration: DiyTaskConfigurationCard(
                key: cardKey,
                name: '预约服务',
                expanded: false,
                loading: false,
                configuration: null,
                onToggle: () {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final layout = tester.widget<NativeConversationTimeline>(
        find.byType(NativeConversationTimeline),
      );
      return (layout.reverse ? layout.children.reversed : layout.children)
          .map((child) => child.key)
          .toList();
    }

    final local = await timeline(const ConversationState(entry: localEntry));
    expect(local.whereType<ValueKey>().last, cardKey);
    expect(find.text(openingText), findsOneWidget);
    expect(find.text('预约服务 · 查看 Skill 配置'), findsOneWidget);
    final restored = await timeline(
      const ConversationState(entry: restoreEntry, messages: [opening, user]),
    );
    expect(
      restored.where(
        (key) => [
          const ValueKey('committed-opening'),
          cardKey,
          const ValueKey('first-user'),
        ].contains(key),
      ),
      [
        const ValueKey('committed-opening'),
        cardKey,
        const ValueKey('first-user'),
      ],
    );
    final noOpening = await timeline(
      const ConversationState(entry: restoreEntry, messages: [user]),
    );
    expect(noOpening.whereType<ValueKey>().first, cardKey);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DIY configuration stays readable through loading and retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const session = 'diy-restore';
    const opening = ConversationMessage(
      id: 'opening',
      role: MessageRole.assistant,
      commandId: 'initial-opening:$session',
      text: '这次要联系谁？',
    );
    final state = ConversationState(
      entry: const ConversationEntry(
        sessionId: session,
        title: '预约服务',
        restore: true,
      ),
      messages: [
        opening,
        for (var index = 0; index < 12; index++)
          ConversationMessage(
            id: 'message-$index',
            role: MessageRole.user,
            text: '预约补充信息 $index',
          ),
      ],
      voiceMode: false,
    );
    var expanded = false;
    var loading = false;
    DiyTaskConfiguration? configuration;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return Scaffold(
              body: ConversationPage(
                state: state,
                modelName: '测试模型',
                onClose: () {},
                onToggle: () {},
                onSend: (_) => false,
                onChoose: (_, _) => false,
                onRetry: () {},
                onNotice: (_) {},
                onModels: () {},
                skillConfiguration: DiyTaskConfigurationCard(
                  key: const ValueKey('test-skill-configuration'),
                  name: '预约服务',
                  expanded: expanded,
                  loading: loading,
                  configuration: configuration,
                  onToggle: () => setState(() {
                    expanded = !expanded;
                    if (expanded && configuration == null) loading = true;
                  }),
                  onRetry: () => setState(() => loading = true),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cardHeader = find.text('预约服务 · 查看 Skill 配置');
    Finder cardArrow(IconData icon) => find.descendant(
      of: find.byKey(const ValueKey('test-skill-configuration')),
      matching: find.byIcon(icon),
    );
    final timeline = find
        .descendant(
          of: find.byKey(const ValueKey('conversation-timeline')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(cardHeader, 160, scrollable: timeline);
    expect(cardArrow(Icons.arrow_right), findsOneWidget);
    await tester.tap(cardHeader);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(cardArrow(Icons.arrow_drop_down), findsOneWidget);
    expect(find.text('Skill 规则'), findsNothing);
    expect(find.text('重试'), findsNothing);
    expect(find.text('正在加载 Skill 配置…').hitTestable(), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('正在加载 Skill 配置…').hitTestable(), findsOneWidget);
    await tester.tap(cardHeader);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(cardHeader);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('正在加载 Skill 配置…').hitTestable(), findsOneWidget);
    expect(
      find.byKey(const ValueKey('conversation-input')).hitTestable(),
      findsOneWidget,
    );
    update(() => loading = false);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('配置加载失败，请重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    await tester.ensureVisible(find.text('重试'));
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('重试'), findsNothing);
    expect(find.text('正在加载 Skill 配置…'), findsOneWidget);
    expect(find.text('配置加载失败，请重试'), findsNothing);

    await tester.ensureVisible(cardHeader);
    await tester.tap(cardHeader);
    await tester.pumpAndSettle();
    update(() {
      loading = false;
      configuration = (
        name: '预约服务',
        version: 2,
        rules: '任务准备（与你沟通）\n${'确认时间和地点。\n' * 24}',
        adoptedChanges: ['改成线上预约'],
      );
    });
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Skill 规则'), findsNothing);
    await tester.tap(cardHeader);
    await tester.pumpAndSettle();
    expect(cardHeader.hitTestable(), findsOneWidget);
    expect(find.text('Skill 规则'), findsOneWidget);
    expect(find.text('原 Skill 规则 · 版本 2'), findsNothing);
    expect(find.text('本次已确认的调整'), findsOneWidget);
    expect(find.text('改成线上预约'), findsOneWidget);
    await tester.tap(cardHeader);
    await tester.pumpAndSettle();
    expect(find.text('Skill 规则'), findsNothing);
    expect(cardHeader.hitTestable(), findsOneWidget);

    update(
      () => configuration = (
        name: '预约服务',
        version: 2,
        rules: '任务准备（与你沟通）\n确认时间和地点。',
        adoptedChanges: [],
      ),
    );
    await tester.tap(cardHeader);
    await tester.pumpAndSettle();
    expect(find.text('Skill 规则'), findsOneWidget);
    expect(find.text('本次已确认的调整'), findsNothing);
    expect(find.text('暂无已确认的调整'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform configuration loading fits narrow large-text layout',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    DiyTaskConfigurationCard(
                      name: '预约服务',
                      expanded: true,
                      loading: true,
                      configuration: null,
                      onToggle: () {},
                      onRetry: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('正在加载 Skill 配置…').hitTestable(), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('重试'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
