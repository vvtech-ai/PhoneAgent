import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../dou/dou_resize_cycle.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/trusted_caller/domain/trusted_caller.dart';
import 'package:phone_agent/features/trusted_caller/domain/trusted_incoming_identity.dart';
import 'package:phone_agent/features/trusted_caller/presentation/pages/trusted_caller_introduction_page.dart';
import 'package:phone_agent/features/trusted_caller/presentation/pages/trusted_identity_credentials_page.dart';
import 'package:phone_agent/features/trusted_caller/presentation/widgets/trusted_identity_certificate.dart';

const _division = Rect.fromLTWH(460, 0, 40, 675);
const _identity = TrustedIncomingIdentity(
  owner: TrustedCallerOwner('synthetic', 'synthetic-phone', 1),
  eventId: 'synthetic-partition',
  verification: TrustedIdentityVerification.verified,
  name: '合成身份长名称合成身份长名称',
  department: '合成部门',
  position: '合成职位',
  company: '合成企业长名称合成企业长名称',
  caller: '12025550100',
  serial: 'synthetic-serial',
  issuer: '合成颁发机构',
  issuedAt: '合成日期',
  callTime: '合成日期',
);

Finder _asset(String suffix) => find.byWidgetPredicate(
  (widget) =>
      widget is Image &&
      widget.image is AssetImage &&
      (widget.image as AssetImage).assetName.endsWith(suffix),
);

Finder get _introBackground => find.byWidgetPredicate(
  (widget) =>
      widget is DecoratedBox &&
      widget.decoration is BoxDecoration &&
      (widget.decoration as BoxDecoration).gradient != null,
);

Future<void> _show(
  WidgetTester tester,
  Widget child,
  ValueNotifier<DouLayoutData> layout, {
  Size size = const Size(960, 675),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => ValueListenableBuilder<DouLayoutData>(
        valueListenable: layout,
        child: child,
        builder: (context, value, child) => DouLayoutScope(
          data: value,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
      ),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
  await douResizeCycle(tester, label: child.runtimeType.toString());
}

ValueNotifier<DouLayoutData> _layout({
  bool divided = false,
  bool enabled = true,
}) => ValueNotifier(
  DouLayoutData(
    enabled: enabled,
    regions: divided
        ? const [
            DouReservedRegion(
              id: 'synthetic-division',
              kind: DouRegionKind.division,
              rect: _division,
            ),
          ]
        : const [],
  ),
);

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('intro foreground avoids division and retains owner $scale', (
      tester,
    ) async {
      final layout = _layout(divided: true);
      addTearDown(layout.dispose);
      var starts = 0, exits = 0;
      await _show(
        tester,
        TrustedCallerIntroductionPage(
          onStart: () => starts++,
          onExit: () => exits++,
        ),
        layout,
        scale: scale,
      );
      expect(
        tester.getRect(_introBackground),
        Offset.zero & const Size(960, 675),
      );
      final owner = tester.state(find.byType(TrustedCallerIntroductionPage));
      if (scale == 1) {
        expect(
          tester
              .getRect(find.byKey(const Key('trusted-introduction-start')))
              .bottom,
          lessThanOrEqualTo(675),
          reason:
              'the normal-height divided pane keeps start on its first screen',
        );
      }
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      final position = scroll.position;
      for (final target in [
        find.text('可信通信组件'),
        find.textContaining('基于"可信通信"'),
        find.byKey(const Key('trusted-introduction-start')),
      ]) {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(tester.getRect(target).overlaps(_division), isFalse);
      }
      final start = find.byKey(const Key('trusted-introduction-start'));
      await tester.tap(start);
      expect(starts, 1);
      layout.value = const DouLayoutData(enabled: true);
      await tester.pumpAndSettle();
      expect(
        tester.state(find.byType(TrustedCallerIntroductionPage)),
        same(owner),
      );
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable)),
        same(scroll),
      );
      expect(scroll.position, same(position));
      await tester.ensureVisible(start);
      await tester.tap(start);
      expect(starts, 1, reason: 'fold removal must not restart SDK admission');
      await tester.dragFrom(const Offset(2, 150), const Offset(150, 0));
      expect(exits, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('credentials avoid division and retain identity $scale', (
      tester,
    ) async {
      final layout = _layout(divided: true);
      addTearDown(layout.dispose);
      var backs = 0;
      await _show(
        tester,
        TrustedIdentityCredentialsPage(
          identity: _identity,
          onBack: () => backs++,
        ),
        layout,
        scale: scale,
      );
      final background = _asset('call_credentials_bg_icon.png');
      expect(tester.getRect(background), Offset.zero & const Size(960, 675));
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      final position = scroll.position;
      for (final target in [
        find.text('来电身份经可信身份认证 Powered by CHAKEN®'),
        find.byType(TrustedIdentityCertificate),
        _asset('call_credentials_home_icon.png'),
      ]) {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(tester.getRect(target).overlaps(_division), isFalse);
      }
      layout.value = const DouLayoutData(enabled: true);
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable)),
        same(scroll),
      );
      expect(scroll.position, same(position));
      expect(
        tester
            .widget<TrustedIdentityCertificate>(
              find.byType(TrustedIdentityCertificate),
            )
            .identity,
        same(_identity),
      );
      expect(
        tester.getRect(find.byType(TrustedIdentityCertificate)).width,
        greaterThan(460),
      );
      final back = _asset('call_credentials_home_icon.png');
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      expect(backs, 1);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [
    Size(430, 626),
    Size(430, 650),
    Size(960, 675),
    Size(720, 960),
    Size(680, 430),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'credentials full background and reachable back $size $scale',
        (tester) async {
          final layout = _layout();
          addTearDown(layout.dispose);
          var backs = 0;
          await _show(
            tester,
            TrustedIdentityCredentialsPage(
              identity: _identity,
              onBack: () => backs++,
            ),
            layout,
            size: size,
            scale: scale,
          );
          expect(
            tester.getRect(_asset('call_credentials_bg_icon.png')),
            Offset.zero & size,
          );
          final back = _asset('call_credentials_home_icon.png');
          await tester.ensureVisible(back);
          await tester.pumpAndSettle();
          expect(tester.getRect(back).bottom, lessThanOrEqualTo(size.height));
          await tester.tap(back);
          expect(backs, 1);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'ordinary credentials keep full-width foreground despite DOU metadata',
    (tester) async {
      final layout = _layout(divided: true, enabled: false);
      addTearDown(layout.dispose);
      await _show(
        tester,
        TrustedIdentityCredentialsPage(identity: _identity, onBack: () {}),
        layout,
      );
      expect(
        tester.getRect(_asset('call_credentials_bg_icon.png')),
        Offset.zero & const Size(960, 675),
      );
      expect(
        tester.getRect(find.byType(TrustedIdentityCertificate)).width,
        greaterThan(460),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
