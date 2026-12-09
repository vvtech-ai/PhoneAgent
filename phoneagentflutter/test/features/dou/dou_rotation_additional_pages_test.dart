import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/settings_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/commerce/domain/invoice.dart';
import 'package:phone_agent/features/commerce/presentation/controller/invoice_controller.dart';
import 'package:phone_agent/features/commerce/presentation/controller/purchase_controller.dart';
import 'package:phone_agent/features/commerce/presentation/pages/purchase_result_page.dart';
import 'package:phone_agent/features/commerce/presentation/widgets/invoice_sheet.dart';
import 'package:phone_agent/features/settings/domain/original_audio_settings.dart';
import 'package:phone_agent/features/settings/domain/outbound_number.dart';
import 'package:phone_agent/features/settings/presentation/controller/outbound_number_controller.dart';
import 'package:phone_agent/features/settings/presentation/pages/original_audio_page.dart';
import 'package:phone_agent/features/settings/presentation/pages/outbound_number_page.dart';

import 'dou_resize_cycle.dart';

class _AudioStore implements OriginalAudioStore {
  int writes = 0;
  @override
  Future<OriginalAudioSettings> read() async =>
      const OriginalAudioSettings(enabled: true);
  @override
  Future<void> write(OriginalAudioSettings value) async {
    writes++;
  }
}

Future<void> _open(
  WidgetTester tester,
  Widget page,
  double scale, {
  _AudioStore? audio,
  bool keyboard = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(960, 675);
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard ? 250 : 0);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (audio != null) originalAudioStoreProvider.overrideWithValue(audio),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        builder: (context, child) => DouLayoutScope(
          data: const DouLayoutData(enabled: true),
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'original audio keeps values and performs no writes on rotation $scale',
      (tester) async {
        final store = _AudioStore();
        await _open(tester, const OriginalAudioPage(), scale, audio: store);
        final slider = find.byKey(const Key('original-gain'));
        await douResizeCycle(tester, target: slider, label: 'original-audio');
        expect(tester.widget<Slider>(slider).value, 50);
        expect(store.writes, 0);
      },
    );

    testWidgets(
      'outbound editor keeps draft and save/delete callbacks on rotation $scale',
      (tester) async {
        var writes = 0;
        await _open(
          tester,
          OutboundNumberPage(
            state: const OutboundNumberState(
              saved: OutboundNumber('13800000000', configured: true),
              draft: '13800000000',
            ),
            onEdit: (_) {},
            onLoad: () async => false,
            onSave: () async {
              writes++;
              return false;
            },
            onDelete: () async {
              writes++;
              return false;
            },
          ),
          scale,
          keyboard: true,
        );
        final input = find.byKey(const Key('outbound-number-input'));
        final controller = tester.widget<TextField>(input).controller!;
        controller.text = '12025550100';
        await douResizeCycle(
          tester,
          target: find.text('保存'),
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
          label: 'outbound-number',
        );
        expect(tester.widget<TextField>(input).controller, same(controller));
        expect(controller.text, '12025550100');
        expect(writes, 0);
      },
    );

    testWidgets(
      'purchase query failure keeps retry reachable on rotation $scale',
      (tester) async {
        var queries = 0;
        await _open(
          tester,
          PurchaseResultPage(
            state: const PurchaseState(error: '合成查询失败，请重试'),
            onBack: () {},
            onQuery: () => queries++,
            onPay: () {},
            onClose: () {},
            onRecovery: () {},
            onConfirmRecovery: () {},
            onSupport: () {},
            onDone: () {},
          ),
          scale,
        );
        await douResizeCycle(tester, label: 'purchase-result-error');
        expect(find.text('合成查询失败，请重试'), findsOneWidget);
        expect(queries, 0);
      },
    );

    testWidgets(
      'invoice form and footer stay reachable through keyboard rotation $scale',
      (tester) async {
        final draft = InvoiceDraft()
          ..selectTitle('COMPANY')
          ..selectType('SPECIAL');
        var submits = 0;
        await _open(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => Align(
                alignment: Alignment.bottomCenter,
                child: InvoiceSheet(
                  cashAmountFen: 3900,
                  state: const InvoiceState(),
                  draft: draft,
                  onClose: () {},
                  onTitle: (_) {},
                  onType: (_) {},
                  onChange: draft.set,
                  onSubmit: () => submits++,
                  onRefresh: () {},
                ),
              ),
            ),
          ),
          scale,
          keyboard: true,
        );
        await douResizeCycle(
          tester,
          target: find.text('提交申请'),
          label: 'invoice',
        );
        expect(submits, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
