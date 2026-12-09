import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/call_model_quality_providers.dart';
import 'package:phone_agent/core/diagnostics/diagnostic_event.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/call_models/domain/call_model_quality.dart';
import 'package:phone_agent/features/call_models/presentation/pages/call_model_sheet.dart';
import 'package:phone_agent/features/speech_habits/data/habit_model_prompt_store.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_providers.dart';
import 'package:phone_agent/features/speech_habits/presentation/widgets/habit_model_support.dart';

import '../../support/pump_ui_transitions.dart';
import 'habit_render_preview.dart';

const unsupported = CallModel(
  id: 'current',
  name: '当前模型',
  description: '',
  available: true,
  active: true,
);

const unavailable = CallModel(
  id: 'supported',
  name: '支持模型 A',
  description: '',
  available: false,
  active: false,
  supportsContactSpeakingHabits: true,
);

class _MemoryPromptStore implements HabitModelPromptStore {
  final shown = <String>{};

  @override
  Future<bool> wasShown(String owner) async => shown.contains(owner);

  @override
  Future<void> markShown(String owner) async {
    shown.add(owner);
  }
}

class _DelayedPromptStorage extends _MemoryPromptStore {
  final readResult = Completer<bool>();

  @override
  Future<bool> wasShown(String owner) => readResult.future;
}

const _eligible = CallModel(
  id: 'eligible',
  name: '支持模型 B',
  description: '沿用原有模型说明',
  available: true,
  active: false,
  supportsContactSpeakingHabits: true,
);

class _PickerModels implements CallModelRepository {
  String active = unsupported.id;
  final selected = <String>[];

  @override
  Future<CallModelCatalog> load() async =>
      CallModelCatalog(active, [unsupported, unavailable, _eligible]);

  @override
  Future<CallModelCatalog> select(String modelId) async {
    selected.add(modelId);
    active = modelId;
    return load();
  }

  @override
  Future<CallVoiceCatalog> loadVoices(String provider) async =>
      const CallVoiceCatalog('', '', []);

  @override
  Future<CallVoiceCatalog> selectVoice(String provider, String voice) =>
      loadVoices(provider);
}

class _PickerQuality implements CallModelQualityRepository {
  @override
  Future<Map<String, CallModelReading>> refresh() async => {};
}

void main() {
  testWidgets('only the speech habits entry scopes the common model picker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preview = HabitRenderPreview();
    await preview.loadFonts(tester);
    final models = _PickerModels();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          habitOwnerProvider.overrideWithValue('picker-owner'),
          callModelRepositoryProvider.overrideWithValue(models),
          callModelQualityRepositoryProvider.overrideWithValue(
            _PickerQuality(),
          ),
        ],
        child: RepaintBoundary(
          key: preview.key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: preview.enabled ? 'HabitAuditText' : null,
            ),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => Column(
                  children: [
                    TextButton(
                      onPressed: () => showHabitSupportedModels(context, ref),
                      child: const Text('查看支持模型'),
                    ),
                    TextButton(
                      onPressed: () => CallModelSheet.open(context),
                      child: const Text('原选择入口'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Future<void> openSupportList() async {
      await tester.tap(find.text('查看支持模型'));
      await tester.pumpUntilUiSettled();
    }

    Future<void> openFromHabits() async {
      await openSupportList();
      await tester.tap(find.text('去选择模型'));
      await tester.pumpUntilUiSettled();
    }

    await openSupportList();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('当前支持模型'), findsOneWidget);
    expect(find.text(unsupported.name), findsNothing);
    expect(
      tester.getTopLeft(find.text('知道了')).dy,
      lessThan(tester.getTopLeft(find.text('去选择模型')).dy),
    );
    await preview.capture(tester, 'v25-model-support-sheet');
    await tester.tapAt(const Offset(16, 16));
    await tester.pumpUntilUiSettled();
    expect(find.byType(BottomSheet), findsNothing);

    await openFromHabits();
    expect(find.text(unsupported.name), findsNothing);
    expect(find.text(unavailable.name), findsOneWidget);
    expect(find.text(_eligible.name), findsOneWidget);
    expect(find.text(_eligible.description), findsOneWidget);
    await preview.capture(tester, 'v25-scoped-picker');
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpUntilUiSettled();
    expect(models.selected, isEmpty);

    await tester.tap(find.text('原选择入口'));
    await tester.pumpUntilUiSettled();
    expect(find.text(unsupported.name), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpUntilUiSettled();

    await openFromHabits();
    await tester.tap(find.text(_eligible.name));
    await tester.pumpUntilUiSettled();
    expect(models.selected, [_eligible.id]);
    expect(find.byType(CallModelSheet), findsNothing);
  });

  test(
    'prompt marker is account scoped and a fresh app container has no marker',
    () async {
      final root = await Directory.systemTemp.createTemp('habit-prompt-test-');
      addTearDown(() => root.delete(recursive: true));
      final original = Directory.fromUri(root.uri.resolve('original/'));
      final replacement = Directory.fromUri(root.uri.resolve('replacement/'));
      final oldStore = AppHabitModelPromptStore(
        directory: () async => original,
      );
      expect(await oldStore.wasShown('account-a'), isFalse);
      await oldStore.markShown('account-a');
      final reopened = AppHabitModelPromptStore(
        directory: () async => original,
      );
      expect(await reopened.wasShown('account-a'), isTrue);
      expect(await reopened.wasShown('account-b'), isFalse);
      await original.delete(recursive: true);
      final reinstalled = AppHabitModelPromptStore(
        directory: () async => replacement,
      );
      expect(await reinstalled.wasShown('account-a'), isFalse);
    },
  );

  testWidgets('records a visible automatic list once per local account', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preview = HabitRenderPreview();
    await preview.loadFonts(tester);
    final catalog = StateProvider(
      (_) => const CallModelCatalog('current', [unsupported, unavailable]),
    );
    final container = ProviderContainer(
      overrides: [
        habitPromptDiagnosticsProvider.overrideWithValue((_) {}),
        habitOwnerProvider.overrideWithValue('account-a'),
        habitModelPromptStorageProvider.overrideWithValue(_MemoryPromptStore()),
        habitModelCatalogProvider.overrideWith(
          (ref) async => ref.watch(catalog),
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
            home: const Scaffold(
              body: SafeArea(child: HabitModelSupportNotice()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('当前支持模型'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('支持模型 A · 当前账号不可选'), findsOneWidget);
    expect(find.text('去选择模型'), findsNothing);
    await preview.capture(tester, '1891-supported-models');
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();

    const other = CallModel(
      id: 'other',
      name: '另一个模型',
      description: '',
      available: true,
      active: true,
    );
    container.read(catalog.notifier).state = const CallModelCatalog('other', [
      other,
      unavailable,
    ]);
    await tester.pumpAndSettle();
    expect(find.text('当前支持模型'), findsNothing);
    await tester.tap(find.text('查看支持模型'));
    await tester.pumpAndSettle();
    expect(find.text('当前支持模型'), findsOneWidget);
  });

  testWidgets('retries the first prompt after another route closes', (
    tester,
  ) async {
    final storage = _DelayedPromptStorage();
    final stages = <DiagnosticHabitPromptStage?>[];
    final navigator = GlobalKey<NavigatorState>();
    final container = ProviderContainer(
      overrides: [
        habitPromptDiagnosticsProvider.overrideWithValue(
          (event) => stages.add(event.habitPromptStage),
        ),
        habitOwnerProvider.overrideWithValue('interrupted-account'),
        habitModelPromptStorageProvider.overrideWithValue(storage),
        habitModelCatalogProvider.overrideWith(
          (ref) async => const CallModelCatalog('current', [unsupported]),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: HabitModelSupportNotice()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('仍可继续学习'), findsOneWidget);
    unawaited(
      navigator.currentState!.push<void>(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('另一页'))),
      ),
    );
    await tester.pumpAndSettle();
    storage.readResult.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('当前支持模型'), findsNothing);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('当前支持模型'), findsOneWidget);
    expect(
      stages,
      containsAllInOrder([
        DiagnosticHabitPromptStage.markerMissing,
        DiagnosticHabitPromptStage.routeCovered,
        DiagnosticHabitPromptStage.shown,
      ]),
    );
  });

  testWidgets('load failure does not consume the automatic hint', (
    tester,
  ) async {
    final fail = StateProvider((_) => true);
    final container = ProviderContainer(
      overrides: [
        habitPromptDiagnosticsProvider.overrideWithValue((_) {}),
        habitOwnerProvider.overrideWithValue('account-b'),
        habitModelPromptStorageProvider.overrideWithValue(_MemoryPromptStore()),
        habitModelCatalogProvider.overrideWith((ref) async {
          if (ref.watch(fail)) throw StateError('offline');
          return const CallModelCatalog('current', [unsupported]);
        }),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: HabitModelSupportNotice()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂时无法获取支持模型'), findsOneWidget);
    expect(find.text('暂无支持模型'), findsNothing);
    container.read(fail.notifier).state = false;
    await tester.pumpAndSettle();
    expect(find.text('当前支持模型'), findsOneWidget);
    expect(find.text('暂无支持模型'), findsOneWidget);
  });
}
