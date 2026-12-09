import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dou_resize_cycle.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/domestic_translation_settings_providers.dart';
import 'package:phone_agent/app/translation_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_page_header.dart';
import 'package:phone_agent/features/settings/presentation/pages/developer_account_models_route.dart';
import 'package:phone_agent/features/settings/presentation/pages/developer_country_picker.dart';
import 'package:phone_agent/features/translation/data/sip/api_domestic_provider_repository.dart';
import 'package:phone_agent/features/translation/presentation/controller/domestic_translation_settings_controller.dart';
import '../../support/developer_tools_fixture.dart';
import '../../support/synthetic_account_api.dart';
import '../translation/domestic_provider_repository_test.dart' show catalog;

const _sizes = [
  Size(430, 626),
  Size(430, 650),
  Size(960, 675),
  Size(720, 960),
  Size(680, 430),
];
const _division = Rect.fromLTWH(430, 0, 20, 675);

void main() {
  for (final partial in [false, true]) {
    for (final size in partial ? const [Size(960, 675)] : _sizes) {
      final layout = DouLayoutData(
        enabled: true,
        regions: partial
            ? const [
                DouReservedRegion(
                  id: 'hinge',
                  kind: DouRegionKind.division,
                  rect: _division,
                ),
              ]
            : const [],
      );
      testWidgets('DOU formal developer tools $size partial=$partial', (
        tester,
      ) async {
        await openDeveloperTools(
          tester,
          size: size,
          layout: layout,
          textScale: 2,
          platform: TargetPlatform.iOS,
        );
        _expectHost(tester, size, partial);
        expect(find.text('列表数据'), findsOneWidget);
          await _reveal(tester, find.text('模拟国家定位'));
        expect(find.text('模拟国家定位'), findsOneWidget);
        await _reveal(tester, find.text('重置所有权限'));
        expect(
          tester.getRect(find.text('重置所有权限')).bottom,
          lessThanOrEqualTo(size.height),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });

      testWidgets(
        'DOU country query/focus and returned ISO $size partial=$partial',
        (tester) async {
          final f = await openDeveloperTools(
            tester,
            size: size,
            layout: layout,
            textScale: 2,
            platform: TargetPlatform.iOS,
          );
          final calledCountry = f.store.value.translationCountry;
          await _reveal(tester, find.text('选择 ›'));
          await tester.tap(find.text('选择 ›'));
          await tester.pumpAndSettle();
          expect(find.byType(DeveloperCountryPicker), findsOneWidget);
          _expectHost(tester, size, partial);
          final search = find.byKey(const Key('developer-country-search'));
          await tester.enterText(search, 'jp');
          await tester.pumpAndSettle();
          final editable = tester.widget<EditableText>(
            find.byType(EditableText),
          );
          expect(editable.focusNode.hasFocus, isTrue);
          expect(editable.controller.text, 'jp');
          expect(find.byKey(const Key('developer-country-CN')), findsNothing);
          final japan = find.byKey(const Key('developer-country-JP'));
          await tester.ensureVisible(japan);
          await tester.pumpAndSettle();
          await tester.tap(japan);
          await tester.pumpAndSettle();
          expect(f.store.value.simulatedCountryIso, 'JP');
          expect(f.store.value.translationCountry, calledCountry);
          expect(f.location.cached!.countryIso, 'CN');
          expect(f.location.requests, 0);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
        },
      );

      testWidgets(
        'DOU account model wire identity unchanged $size partial=$partial',
        (tester) async {
          final server = SyntheticAccountApi()
            ..data = catalog('QWEN_OMNI_PLUS');
          addTearDown(server.api.close);
          final f = await openDeveloperTools(
            tester,
            size: size,
            layout: layout,
            textScale: 2,
            platform: TargetPlatform.iOS,
            overrides: [
              accountApiProvider.overrideWithValue(server.api),
              domesticTranslationSettingsProvider.overrideWith(
                (_) => DomesticTranslationSettingsController(
                  repository: ApiDomesticProviderRepository(server.api),
                  isCurrent: () => true,
                )..load(),
              ),
            ],
          );
          final before = f.container.read(translationSetupProvider).value;
          await _reveal(tester, find.text('查看 ›'));
          await tester.tap(find.text('查看 ›'));
          await tester.pumpAndSettle();
          expect(find.byType(DeveloperAccountModelsRoute), findsOneWidget);
          _expectHost(tester, size, partial);
          server.data = catalog('DOUBAO');
          await _reveal(tester, find.text('设为账号偏好'));
          await tester.tap(find.text('设为账号偏好'));
          await tester.pumpAndSettle();
          expect(server.requests.last.method, 'PUT');
          expect(server.requests.last.data, {
            'region': 'DOMESTIC',
            'provider': 'DOUBAO',
          });
          final after = f.container.read(translationSetupProvider).value;
          expect(after.domesticModelId, before.domesticModelId);
          expect(after.overseasModelId, before.overseasModelId);
          expect(after.simulatedCountryIso, before.simulatedCountryIso);
          await tester.tap(find.byTooltip('返回'));
          await tester.pumpAndSettle();
          expect(find.text('开发者功能'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
        },
      );
    }
  }

  testWidgets('DOU wrapper never unlocks developer preferences', (
    tester,
  ) async {
    final f = await openDeveloperTools(
      tester,
      unlocked: false,
      size: const Size(430, 626),
      textScale: 2,
      layout: const DouLayoutData(enabled: true),
    );
    _expectHost(tester, const Size(430, 626), false);
    expect(find.text('开发者入口尚未解锁'), findsOneWidget);
    expect(find.text('模拟国家定位'), findsNothing);
    expect(f.store.reads, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('non-DOU formal developer keeps old left return $platform', (
      tester,
    ) async {
      await openDeveloperTools(
        tester,
        size: const Size(430, 626),
        textScale: 2,
        layout: const DouLayoutData(),
        platform: platform,
      );
      expect(tester.getRect(find.byTooltip('返回')).left, 8);
      expect(tester.getRect(find.byType(NativePageHeader)).width, 430);
      expect(
        find.byKey(const ValueKey('dou-page-action-scroll')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
}

void _expectHost(WidgetTester tester, Size size, bool partial) {
  final header = tester.getRect(find.byType(NativePageHeader));
  if (size.width != 720) {
    expect(
      tester.getRect(find.byTooltip('返回')).left,
      greaterThanOrEqualTo(header.right),
    );
  }
  if (partial) {
    expect(header.overlaps(_division), isFalse);
    final list = find.byType(ListView).first;
    expect(tester.getRect(list).overlaps(_division), isFalse);
  }
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await douResizeCycle(tester, label: 'developer-route');
  if (target.evaluate().isEmpty) {
    final list = find.byType(ListView).first;
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}
