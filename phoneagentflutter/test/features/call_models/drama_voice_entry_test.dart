import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/call_models/presentation/pages/call_voices_page.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/call_models/domain/clone_voice.dart';
import 'package:phone_agent/features/call_models/presentation/controller/call_model_controller.dart';
import 'package:phone_agent/features/call_models/presentation/controller/drama_voice_entry_policy.dart';
import 'package:phone_agent/features/call_models/presentation/widgets/clone_voice_card.dart';

CallModelState eligible({
  String model = '202610210000000321',
  bool asset = true,
  bool professional = true,
  bool settingsAvailable = false,
  String? assetModel,
  int? pricePoints = 300,
  bool candidate = false,
  bool needsRefresh = false,
}) => CallModelState(
  catalog: CallModelCatalog(model, [
    CallModel(
      id: model,
      name: 'FireRed Drama 3',
      description: '',
      available: true,
      active: true,
      supportsVoiceClone: true,
      supportsProfessionalVoiceClone: professional,
    ),
  ]),
  voiceProvider: model,
  voices: const CallVoiceCatalog('system', 'AI', []),
  cloneNeedsRefresh: needsRefresh,
  clone: CloneVoiceSnapshot(
    modelId: assetModel ?? model,
    available: true,
    pricePoints: pricePoints,
    currentStatus: 'READY',
    currentHasAsset: asset,
    professionalSettingsAvailable: settingsAvailable,
    candidateStatus: candidate ? 'READY' : '',
    candidateBillingStatus: candidate ? 'CHARGED' : '',
  ),
);
void main() {
  test('entry follows published training capability and current clone', () {
    expect(canConfigureDramaClone(eligible()), false);
    expect(canConfigureDramaClone(eligible(settingsAvailable: true)), true);
    expect(
      canConfigureDramaClone(eligible(model: 'other', settingsAvailable: true)),
      true,
    );
    expect(
      canConfigureDramaClone(
        eligible(professional: false, settingsAvailable: true),
      ),
      false,
    );
    expect(
      canConfigureDramaClone(eligible(asset: false, settingsAvailable: true)),
      false,
    );
    expect(
      canConfigureDramaClone(
        eligible(candidate: true, settingsAvailable: true),
      ),
      false,
    );
    expect(
      canConfigureDramaClone(
        eligible(needsRefresh: true, settingsAvailable: true),
      ),
      false,
    );
    expect(
      canConfigureDramaClone(
        eligible(assetModel: 'another-model', settingsAvailable: true),
      ),
      false,
    );
  });
  testWidgets(
    'voice panel shows clone cost with either training setting and aligns eligible training right',
    (tester) async {
      Future<void> show(CallModelState state) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CallVoicesPage(
              state: state,
              onBack: () {},
              onRetry: () {},
              onSelect: (_) {},
              onSelectClone: () {},
              onCreateClone: () {},
              onProfessionalTraining: () {},
            ),
          ),
        ),
      );
      await show(eligible(asset: false));
      expect(find.text('专业声音训练'), findsNothing);
      final clone = find.byKey(const ValueKey('voice-create-clone'));
      expect(clone, findsOneWidget);
      expect(
        find.descendant(of: clone, matching: find.text('300')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('声音克隆，300积分'), findsOneWidget);
      await show(eligible(asset: false, pricePoints: null));
      expect(
        find.descendant(of: clone, matching: find.text('—')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('声音克隆，价格暂不可用'), findsOneWidget);
      await show(eligible());
      final action = find.widgetWithText(TextButton, '专业声音训练');
      expect(action, findsOneWidget);
      expect(
        tester.getCenter(action).dx,
        greaterThan(
          tester.view.physicalSize.width / tester.view.devicePixelRatio * .7,
        ),
      );
      await show(eligible(professional: false, asset: false));
      expect(find.text('专业声音训练'), findsNothing);
      expect(
        find.descendant(of: clone, matching: find.text('300')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('声音克隆，300积分'), findsOneWidget);
    },
  );

  testWidgets('professional entry waits for the clone button decision', (
    tester,
  ) async {
    var cloneTaps = 0;
    var trainingTaps = 0;
    Future<void> show(
      CallModelState state, {
      bool hasCloneAction = true,
      bool trainingReady = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CallVoicesPage(
            state: state,
            onBack: () {},
            onRetry: () {},
            onSelect: (_) {},
            onSelectClone: () {},
            onCreateClone: hasCloneAction ? () => cloneTaps++ : null,
            onProfessionalTraining: trainingReady ? null : () => trainingTaps++,
          ),
        ),
      ),
    );

    final clone = find.byKey(const ValueKey('voice-create-clone'));
    final training = find.widgetWithText(TextButton, '专业声音训练');
    final empty = eligible(asset: false);

    await show(empty.copy(cloneLoading: true));
    expect(clone, findsNothing);
    expect(training, findsNothing);

    await show(empty);
    expect(clone, findsOneWidget);
    expect(training, findsNothing);
    await tester.tap(clone);
    expect(cloneTaps, 1);

    final unreadable = empty.copy(cloneError: '克隆音色读取失败，请重试');
    await show(unreadable.copy(cloneNeedsRefresh: true));
    expect(clone, findsNothing);
    expect(training, findsNothing);

    await show(unreadable);
    expect(clone, findsNothing);
    expect(training, findsOneWidget);
    await tester.tap(training);
    expect(trainingTaps, 1);
    expect(cloneTaps, 1);

    await show(empty, hasCloneAction: false);
    expect(clone, findsNothing);
    expect(training, findsOneWidget);

    await show(unreadable, trainingReady: true);
    expect(training, findsNothing);

    await show(eligible(model: '202610210000000322', professional: false));
    expect(training, findsNothing);
  });

  testWidgets('configuration hotspot is independent of select and preview', (
    tester,
  ) async {
    var selected = 0, played = 0, configured = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CloneVoiceCard(
            state: eligible(settingsAvailable: true),
            onSelect: () => selected++,
            onRefresh: () {},
            onPreview: () => played++,
            onConfigure: () => configured++,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('drama-clone-configure')));
    await tester.pump();
    expect(configured, 1);
    expect(selected, 0);
    expect(played, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a quick clone only keeps the training entry', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CallVoicesPage(
            state: eligible(),
            onBack: () {},
            onRetry: () {},
            onSelect: (_) {},
            onSelectClone: () {},
            onConfigureClone: () {},
            onProfessionalTraining: () {},
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('drama-clone-configure')), findsNothing);
    expect(find.byKey(const ValueKey('selectCloneVoice')), findsOneWidget);
    expect(find.text('专业声音训练'), findsOneWidget);
  });
  testWidgets('disabled models hide configuration even if callback provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CloneVoiceCard(
            state: eligible(model: 'QWEN_OMNI_PLUS', professional: false),
            onSelect: () {},
            onRefresh: () {},
            onConfigure: () {},
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('drama-clone-configure')), findsNothing);
  });
}
