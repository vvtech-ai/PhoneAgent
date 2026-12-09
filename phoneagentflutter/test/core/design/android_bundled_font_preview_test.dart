import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/android_bundled_font.dart';
import 'package:phone_agent/core/design/android_font_weight.dart';
import 'package:phone_agent/core/design/native_page_header.dart';
import 'package:phone_agent/features/commerce/domain/commerce_catalog.dart';
import 'package:phone_agent/features/commerce/presentation/controller/catalog_controller.dart';
import 'package:phone_agent/features/commerce/presentation/widgets/membership_balance_card.dart';
import 'package:phone_agent/features/commerce/presentation/widgets/membership_period_card.dart';

const _title = '账号管理';
const _amount = '1,500';
const _price = '¥99';
const _input = '张三 Alice · +86 138 0013 8000';
const _referenceFont = 'MiSansDeviceReference';
const _candidateFont = AndroidBundledFont.familyName;

void main() {
  final path = Platform.environment['ANDROID_FONT_PREVIEW_DIR'];
  testWidgets('render bundled Android font comparison at 1x and 2x', (
    tester,
  ) async {
    final output = Directory(path!);
    await tester.runAsync(() async {
      for (final entry in {
        _referenceFont: 'misans-device-reference.ttf',
        'sans-serif': 'misans-device-reference.ttf',
        _candidateFont: 'NotoSansSC.ttf',
        'MaterialIcons': 'MaterialIcons-Regular.otf',
      }.entries) {
        final loader = FontLoader(entry.key)
          ..addFont(
            File('${output.path}/${entry.value}')
                .readAsBytes()
                .then(ByteData.sublistView),
          );
        await loader.load();
      }
    });
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final metrics = <String, Object>{};
    for (final scale in [1, 2]) {
      tester.view.physicalSize = Size(1206, scale == 1 ? 500 : 695);
      const capture = ValueKey('capture');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: TargetPlatform.android,
            fontFamily: _candidateFont,
            colorSchemeSeed: const Color(0xff0a84ff),
          ),
          home: RepaintBoundary(
            key: capture,
            child: ColoredBox(
              color: const Color(0xffedf0f5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Panel('旧字重参考', _referenceFont, scale, calibrate: true),
                  _Panel('新版标准引擎', _referenceFont, scale),
                  _Panel('随包字体候选', _candidateFont, scale),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(_title), findsNWidgets(3));
      expect(find.text(_amount), findsNWidgets(3));

      List<double> widths(String value) =>
          find.text(value).evaluate().map((element) {
            final rich = find.descendant(
              of: find.byElementPredicate((candidate) => candidate == element),
              matching: find.byType(RichText),
            );
            final paragraph = tester.renderObject<RenderParagraph>(rich);
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: value.length),
            );
            return boxes
                .map((box) => box.right - box.left)
                .reduce((a, b) => a > b ? a : b);
          }).toList();
      metrics['${scale}x'] = {
        'title': widths(_title),
        'amount': widths(_amount),
        'price': widths(_price),
      };
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(capture),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('${output.path}/comparison-${scale}x.png')
              .writeAsBytes(png!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }
    await tester.enterText(find.byType(TextFormField).last, '新输入 123');
    await tester.pump();
    expect(find.text('新输入 123'), findsOneWidget);
    File('${output.path}/metrics.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(metrics));
  }, skip: path == null);
}

class _Panel extends StatelessWidget {
  const _Panel(this.label, this.family, this.scale, {this.calibrate = false});

  final String label;
  final String family;
  final int scale;
  final bool calibrate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 390,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: _candidateFont,
                color: Color(0xff344054),
                fontSize: 15,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          Theme(
            data: theme.copyWith(
              textTheme: theme.textTheme.apply(fontFamily: family),
            ),
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale.toDouble())),
              child: AndroidFontWeight(
                verifiedMiSans: calibrate,
                child: Material(
                  color: const Color(0xfff7f8fb),
                  child: Column(
                    children: [
                      NativePageHeader(title: _title, onBack: () {}),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: MembershipBalanceCard(
                          availablePoints: 1500,
                          heldPoints: 0,
                          onPoints: () {},
                          onLedger: () {},
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: MembershipPeriodCard(
                          state: const CatalogState(),
                          offer: const ProductOffer(
                            productId: 'preview',
                            name: '会员套餐',
                            productType: 'MEMBERSHIP',
                            level: 'BASIC',
                            months: 1,
                            cashAmountFen: 9900,
                            basePoints: 0,
                            bonusPoints: 0,
                            currency: 'CNY',
                            channel: 'ALIPAY',
                            available: true,
                          ),
                          onSelect: () {},
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: TextFormField(
                          initialValue: _input,
                          style: TextStyle(
                            fontWeight: FontWeight.w400,
                            fontVariations: calibrate
                                ? const [FontVariation.weight(330)]
                                : null,
                          ),
                          decoration: const InputDecoration(
                            labelText: '联系人',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
