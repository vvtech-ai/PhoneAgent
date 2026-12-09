import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/call_models/domain/drama_voice_settings.dart';
import 'package:phone_agent/features/call_models/presentation/controller/drama_voice_settings_controller.dart';
import 'package:phone_agent/features/call_models/presentation/pages/drama_voice_settings_page.dart';
import 'package:phone_agent/features/call_models/presentation/widgets/drama_voice_parameter.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_preview_player.dart';
import 'package:phone_agent/core/design/native_confirmation_dialog.dart';
import 'package:phone_agent/core/network/account_session.dart';

Map<String, Object> params([num speed = 1]) => {
  'speed': speed,
  'volume': 0,
  'temperature': .7,
  'top_p': .7,
  'repetition_penalty': 1.2,
  'chunk_length': 300,
  'latency': 'normal',
};
const testModelId = '202610210000000321';

DramaVoiceConfiguration configuration({
  DramaDraft? value,
  int? version,
  bool editable = true,
}) => DramaVoiceConfiguration(
  modelId: testModelId,
  editable: editable,
  value: value ?? DramaDraft(params()),
  defaults: DramaDraft(params(.95)),
  rowVersion: version,
);

class Repo implements DramaVoiceSettingsRepository {
  int loads = 0, previews = 0, cancels = 0, saves = 0;
  Completer<DramaVoiceConfiguration>? pendingSave;
  Object? saveError;
  bool fail = false;
  DramaVoiceConfiguration value = configuration();
  Completer<Uint8List>? pending;
  @override
  Future<DramaVoiceConfiguration> load(String modelId) async {
    loads++;
    if (fail) throw StateError('failure');
    expect(modelId, testModelId);
    return value;
  }

  @override
  Future<DramaVoiceConfiguration> save(
    DramaVoiceConfiguration target,
    DramaDraft draft,
  ) async {
    saves++;
    if (saveError != null) throw saveError!;
    if (pendingSave != null) return pendingSave!.future;
    value = configuration(value: draft, version: (target.rowVersion ?? -1) + 1);
    return value;
  }

  @override
  Future<Uint8List> preview(
    DramaVoiceConfiguration tag,
    DramaDraft draft,
    String text,
  ) async {
    previews++;
    return pending == null ? Uint8List(50) : pending!.future;
  }

  @override
  void cancelPreview() {
    cancels++;
  }
}

class Player implements ClonePreviewPlayer {
  int plays = 0, stops = 0;
  @override
  Future<void> play(Uint8List bytes) async {
    plays++;
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> close() async {
    stops++;
  }
}

class Fixture {
  final repo = Repo(), player = Player();
  bool current = true;
  Completer<bool>? available;
  late final c = DramaVoiceSettingsController(
    repository: repo,
    player: player,
    modelId: '202610210000000321',
    isCurrent: () => current,
    checkAvailable: () => available?.future ?? Future.value(true),
  );
}

void main() {
  testWidgets(
    'speed and quality options share one track and respect editing lock',
    (tester) async {
      String? selection;
      Future<void> show(String value, ValueChanged<String>? onChanged) =>
          tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 300,
                    child: DramaVoiceLatencyControl(
                      value: value,
                      onChanged: onChanged,
                    ),
                  ),
                ),
              ),
            ),
          );
      Finder option(String text) => find.widgetWithText(TextButton, text);
      await show('normal', (value) => selection = value);
      final quality = option('保质量');
      final balanced = option('平衡');
      final latency = option('低延迟');
      expect(tester.getSize(quality).width, tester.getSize(balanced).width);
      expect(tester.getCenter(latency).dy, tester.getCenter(quality).dy);
      expect(
        tester.widget<Text>(find.text('保质量')).style?.fontWeight,
        FontWeight.w600,
      );
      await tester.tap(balanced);
      expect(selection, 'balanced');
      await show('balanced', null);
      expect(tester.widget<TextButton>(balanced).onPressed, isNull);
      expect(
        tester.widget<Text>(find.text('平衡')).style?.fontWeight,
        FontWeight.w600,
      );
    },
  );

  test('numeric equality and legal off-grid value retained', () {
    expect(DramaDraft(params(1)).same(DramaDraft(params(1.0))), true);
    final v = DramaDraft(params(1.123));
    expect(v.parameters['speed'], 1.123);
    expect(
      () => DramaDraft({...params(), 'chunk_length': 100.5}),
      throwsFormatException,
    );
    expect(
      () => DramaDraft({...params(), 'voice': 'other'}),
      throwsFormatException,
    );
    expect(
      () => DramaDraft({...params(), 'speed': double.nan}),
      throwsFormatException,
    );
  });
  test(
    'first defaults load cleanly and restoring defaults requires save',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.c.load();
      expect(f.c.canSave, false);
      expect(f.c.pageDirty, false);
      f.c.restore();
      expect(f.c.draft!.parameters['speed'], .95);
      expect(await f.c.save(), true);
      expect(f.c.configuration!.rowVersion, 0);
      expect(f.c.pageDirty, false);
      expect(f.repo.saves, 1);
      expect(f.repo.previews, 0);
    },
  );
  test(
    'quick clone can read but cannot mutate or preview parameters',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      f.repo.value = configuration(editable: false);
      await f.c.load();
      expect(f.c.configuration, isNotNull);
      expect(f.c.editable, false);
      f.c.change('speed', 1.15);
      await f.c.preview('试听');
      expect(await f.c.save(), false);
      expect(f.c.pageDirty, false);
      expect(f.repo.previews, 0);
      expect(f.repo.saves, 0);
    },
  );
  test('saving locks edits, duplicate submits, reload and preview', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    f.c.change('volume', 2);
    f.repo.pendingSave = Completer<DramaVoiceConfiguration>();
    final run = f.c.save();
    await Future<void>.delayed(Duration.zero);
    expect(f.c.saving, true);
    expect(f.c.editable, false);
    f.c.change('volume', 3);
    f.c.restore();
    await f.c.load();
    await f.c.preview('试听');
    expect(await f.c.save(), false);
    expect(f.c.draft!.parameters['volume'], 2);
    expect(f.repo.loads, 1);
    expect(f.repo.previews, 0);
    expect(f.repo.saves, 1);
    f.repo.pendingSave!.complete(configuration(value: f.c.draft!, version: 1));
    expect(await run, true);
    expect(f.c.saving, false);
    expect(f.c.canSave, false);
    expect(f.c.pageDirty, false);
  });
  test('business failure retains draft; conflict reads version without automatic POST retry', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    f.c.change('speed', 1.15);
    f.repo.saveError = const ApiCodeFailure('AC0001', statusCode: 400);
    expect(await f.c.save(), false);
    expect(f.c.pageDirty, true);
    expect(f.repo.loads, 1);
    f.repo.saveError = const ApiCodeFailure('AC0005', statusCode: 409);
    f.repo.value = configuration(version: 9);
    expect(await f.c.save(), false);
    expect(f.repo.saves, 2);
    expect(f.c.configuration!.rowVersion, 9);
    expect(f.c.draft!.parameters['speed'], 1.15);
    expect(f.c.error, contains('核对'));
  });
  test('uncertain save reads actual state, never resubmits; failed read blocks next POST', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    f.c.change('speed', 1.15);
    f.repo.saveError = ApiFailure.network;
    f.repo.value = configuration(value: f.c.draft!, version: 1);
    expect(await f.c.save(), true);
    expect(f.repo.saves, 1);
    expect(f.c.pageDirty, false);
    expect(f.c.configuration!.rowVersion, 1);
    f.c.change('volume', 2);
    f.repo.fail = true;
    expect(await f.c.save(), false);
    expect(f.c.needsRefresh, true);
    expect(f.c.draft!.parameters['volume'], 2);
    expect(f.c.canSave, false);
    await f.c.save();
    expect(f.repo.saves, 2);
    f.repo.fail = false;
    await f.c.refreshUncertainSave();
    expect(f.c.needsRefresh, false);
    expect(f.c.draft!.parameters['volume'], 2);
    expect(f.c.canSave, true);
  });
  test(
    'late saved response after account invalidation cannot update page',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.c.load();
      f.c.change('speed', 1.15);
      final target = f.c.configuration!;
      f.repo.pendingSave = Completer<DramaVoiceConfiguration>();
      final run = f.c.save();
      await Future<void>.delayed(Duration.zero);
      f.current = false;
      f.c.invalidate();
      f.repo.pendingSave!.complete(target);
      expect(await run, false);
      expect(f.c.configuration, isNull);
      expect(f.c.saving, false);
    },
  );
  test('failed discard reload preserves old drafts', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    f.c.change('volume', 1);
    f.repo.fail = true;
    await f.c.load(discard: true);
    expect(f.c.draft!.parameters['volume'], 1);
    expect(f.c.pageDirty, true);
    expect(f.c.error, isNotEmpty);
  });
  test(
    'generation locks edits and an explicit cancel rejects late audio',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.c.load();
      f.repo.pending = Completer<Uint8List>();
      final run = f.c.preview('试听');
      await Future<void>.delayed(Duration.zero);
      expect(f.repo.previews, 1);
      f.c.change('speed', 1.1);
      expect(f.c.editable, false);
      expect(f.c.draft!.parameters['speed'], 1);
      await f.c.stopPreview();
      f.repo.pending!.complete(Uint8List(50));
      await run;
      expect(f.player.plays, 0);
      expect(f.c.phase, DramaPreviewPhase.idle);
    },
  );
  test(
    'cancelling during availability check prevents the stale request',
    () async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await f.c.load();
      f.available = Completer<bool>();
      final run = f.c.preview('试听');
      await Future<void>.delayed(Duration.zero);
      expect(f.c.editable, false);
      f.c.change('speed', 1.15);
      expect(f.c.draft!.parameters['speed'], 1);
      await f.c.stopPreview();
      f.available!.complete(true);
      await run;
      expect(f.repo.previews, 0);
      expect(f.player.plays, 0);
    },
  );
  test('text validation and lost account do not play or persist', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    await f.c.preview('');
    expect(f.repo.previews, 0);
    await f.c.preview(List.filled(501, '字').join());
    expect(f.repo.previews, 0);
    expect(f.c.pageDirty, false);
    f.current = false;
    f.c.invalidate();
    expect(f.c.configuration, isNull);
    expect(f.c.canSave, false);
  });
  test('confirmed lost clone disables editing and preview without sending audio request', () async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await f.c.load();
    f.c.change('speed', 1.15);
    f.available = Completer<bool>()..complete(false);
    await f.c.preview('试听');
    expect(f.repo.previews, 0);
    expect(f.c.current, false);
    expect(f.c.canSave, false);
    expect(f.c.error, contains('已不可用'));
    f.c.change('speed', 1.2);
    expect(f.c.draft!.parameters['speed'], 1.15);
  });
  testWidgets('UI save succeeds and dirty exit uses standard dialog', (
    tester,
  ) async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => DramaVoiceSettingsPage(controller: f.c),
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('drama-save')))
          .onPressed,
      isNotNull,
    );
    expect(find.text('一键预设'), findsNothing);
    f.c.change('volume', 1);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('drama-save')));
    await tester.pumpAndSettle();
    expect(find.text('打开'), findsOneWidget);
    expect(f.c.pageDirty, false);
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    f.c.change('speed', 1.15);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NativeConfirmationDialog), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.text('打开'), findsOneWidget);
  });
  testWidgets(
    'settings shows top preview, one separator per row and freezes during generation',
    (tester) async {
      final f = Fixture();
      addTearDown(f.c.dispose);
      await tester.pumpWidget(
        MaterialApp(home: DramaVoiceSettingsPage(controller: f.c)),
      );
      await tester.pumpAndSettle();

      final preview = find.byKey(const ValueKey('drama-preview'));
      final finish = find.byKey(const ValueKey('drama-save'));
      final speed = find.byKey(const ValueKey('drama-param:speed'));
      final editableTheme = SliderTheme.of(tester.element(speed));
      expect(editableTheme.activeTrackColor, const Color(0xFF0A84FF));
      expect(editableTheme.disabledActiveTrackColor, const Color(0xFFB9BFC9));
      expect(find.text('声音设置'), findsOneWidget);
      expect(find.text('我的克隆音色'), findsOneWidget);
      expect(find.text('克隆成功'), findsOneWidget);
      expect(find.text('恢复默认'), findsNothing);
      expect(find.byType(ActionChip), findsNothing);
      expect(
        tester.getTopLeft(preview).dy,
        lessThan(tester.getTopLeft(speed).dy),
      );

      await tester.tap(find.text('高级设置'));
      await tester.pumpAndSettle();
      final expansion = tester.widget<ExpansionTile>(
        find.byType(ExpansionTile),
      );
      expect(expansion.shape, const Border());
      expect(expansion.collapsedShape, const Border());
      expect(expansion.children.whereType<Divider>().length, 4);
      expect(expansion.children.last, isNot(isA<Divider>()));
      await tester.tap(find.text('高级设置'));
      await tester.pumpAndSettle();

      f.repo.pending = Completer<Uint8List>();
      await tester.tap(preview);
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.bySemanticsLabel('正在生成试听'), findsOneWidget);
      expect(tester.widget<TextButton>(preview).onPressed, isNull);
      expect(tester.widget<Slider>(speed).onChanged, isNull);
      expect(tester.widget<FilledButton>(finish).onPressed, isNull);
      await tester.scrollUntilVisible(
        find.byType(TextField),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      f.repo.pending!.complete(Uint8List(50));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      expect(f.player.plays, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('saving shows progress, locks controls and prevents leaving', (
    tester,
  ) async {
    final f = Fixture();
    addTearDown(f.c.dispose);
    await tester.pumpWidget(
      MaterialApp(home: DramaVoiceSettingsPage(controller: f.c)),
    );
    await tester.pumpAndSettle();
    f.c.change('volume', 2);
    f.repo.pendingSave = Completer<DramaVoiceConfiguration>();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('drama-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(f.c.saving, true);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('drama-param:speed')))
          .onChanged,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('drama-save')))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(NativeConfirmationDialog), findsNothing);
    expect(find.byType(DramaVoiceSettingsPage), findsOneWidget);
    f.repo.pendingSave!.complete(configuration(value: f.c.draft!, version: 1));
    await tester.pumpAndSettle();
    expect(f.c.pageDirty, false);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('small screen doubled text scrolls without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final f = Fixture();
    addTearDown(f.c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: DramaVoiceSettingsPage(controller: f.c),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -2400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
