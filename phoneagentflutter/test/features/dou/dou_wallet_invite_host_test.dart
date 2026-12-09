import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dou_resize_cycle.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/invite_providers.dart';
import 'package:phone_agent/app/points_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_page_header.dart';
import 'package:phone_agent/features/invite/domain/invite.dart';
import 'package:phone_agent/features/invite/presentation/pages/invite_activity_route.dart';
import 'package:phone_agent/features/invite/presentation/pages/invite_records_page.dart';
import 'package:phone_agent/features/points/domain/points_wallet.dart'
    as wallet;
import 'package:phone_agent/features/points/presentation/controller/points_wallet_controller.dart';
import 'package:phone_agent/features/points/presentation/pages/points_wallet_page.dart';
import 'package:phone_agent/features/points/presentation/pages/points_wallet_route.dart';
import '../invite/invite_fakes.dart';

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
      testWidgets('DOU wallet/ledger real host $size partial=$partial', (
        tester,
      ) async {
        addTearDown(tester.view.reset);
        final points = _Points();
        await _open(
          tester,
          size,
          const PointsWalletRoute(),
          points: points,
          partial: partial,
        );
        _expectFrame(tester, size, partial: partial);
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          const Color(0xFFF6F7F9),
        );
        final reads = points.accountReads;
        final list = find.descendant(
          of: find.byType(PointsWalletPage),
          matching: find.byType(ListView),
        );
        await tester.drag(list, const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(points.accountReads, reads + 1);
        final ledger = find.text('积分流水  ›');
        await tester.ensureVisible(ledger);
        await tester.pumpAndSettle();
        await tester.tap(ledger);
        await tester.pumpAndSettle();
        expect(find.byType(PointsLedgerPage), findsOneWidget);
        _expectFrame(tester, size, partial: partial);
        final ledgerList = find.descendant(
          of: find.byType(PointsLedgerPage),
          matching: find.byType(ListView),
        );
        final last = find.byKey(const ValueKey('points-ledger-11'));
        await tester.scrollUntilVisible(
          last,
          200,
          scrollable: find
              .descendant(of: ledgerList, matching: find.byType(Scrollable))
              .first,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(last).bottom,
          lessThanOrEqualTo(tester.getRect(ledgerList).bottom),
        );
        await tester.tap(find.byTooltip('返回'));
        await tester.pumpAndSettle();
        expect(find.byType(PointsWalletPage), findsOneWidget);
        await tester.tap(find.byTooltip('返回'));
        await tester.pumpAndSettle();
        expect(find.text('open-fixture-route'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('DOU activity real host $size partial=$partial', (
        tester,
      ) async {
        addTearDown(tester.view.reset);
        final invite = _Invite();
        await _open(
          tester,
          size,
          const InviteActivityRoute(title: '福利'),
          invite: invite,
          partial: partial,
        );
        _expectFrame(tester, size, partial: partial);
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          const Color(0xFFF5F7FA),
        );
        final reads = invite.activities;
        final verticalList = find.descendant(
          of: find.byType(InviteActivityRoute),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is ListView && widget.scrollDirection == Axis.vertical,
          ),
        );
        await tester.drag(verticalList, const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(invite.activities, reads + 1);
        final records = find.text('邀请记录');
        await tester.ensureVisible(records);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(records).bottom,
          lessThanOrEqualTo(tester.getRect(verticalList).bottom),
        );
        await tester.tap(records);
        await tester.pumpAndSettle();
        expect(find.byType(InviteRecordsPage), findsOneWidget);
        expect(invite.recordCalls, 1);
        await tester.tap(find.byTooltip('返回'));
        await tester.pumpAndSettle();
        expect(find.text('福利'), findsOneWidget);
        await tester.tap(find.byTooltip('返回'));
        await tester.pumpAndSettle();
        expect(find.text('open-fixture-route'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('non-DOU route header/background stay original $platform', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      for (final page in [
        const PointsWalletRoute(),
        const InviteActivityRoute(title: '福利'),
      ]) {
        await _open(
          tester,
          const Size(430, 626),
          page,
          enabled: false,
          platform: platform,
        );
        expect(tester.getRect(find.byTooltip('返回')).left, 8);
        expect(tester.getRect(find.byType(NativePageHeader)).width, 430);
        expect(
          find.byKey(const ValueKey('dou-page-action-scroll')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
    });
  }
}

void _expectFrame(WidgetTester tester, Size size, {required bool partial}) {
  final header = tester.getRect(find.byType(NativePageHeader));
  final back = tester.getRect(find.byTooltip('返回'));
  if (size.width != 720) expect(back.left, greaterThanOrEqualTo(header.right));
  if (partial) expect(header.overlaps(_division), isFalse);
  expect(back.width, greaterThanOrEqualTo(48));
  expect(back.height, greaterThanOrEqualTo(48));
}

Future<void> _open(
  WidgetTester tester,
  Size size,
  Widget page, {
  _Points? points,
  _Invite? invite,
  bool partial = false,
  bool enabled = true,
  TargetPlatform platform = TargetPlatform.iOS,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  final pointsPort = points ?? _Points();
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        loginEpochProvider.overrideWithValue(1),
        pointsWalletControllerProvider.overrideWith(
          (_) => PointsWalletController(pointsPort)..initialize(),
        ),
        pointsBillingProvider.overrideWith((_) async => 100),
        inviteRepositoryProvider.overrideWithValue(invite ?? _Invite()),
        inviteDeviceProvider.overrideWithValue(FakeInviteDevice()),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: platform),
        builder: (context, child) => DouLayoutScope(
          data: DouLayoutData(
            enabled: enabled,
            regions: partial
                ? const [
                    DouReservedRegion(
                      id: 'hinge',
                      kind: DouRegionKind.division,
                      rect: _division,
                    ),
                  ]
                : const [],
          ),
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push<void>(MaterialPageRoute(builder: (_) => page)),
              child: const Text('open-fixture-route'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open-fixture-route'));
  await tester.pumpAndSettle();
  await douResizeCycle(tester, label: page.runtimeType.toString());
}

class _Invite extends FakeInviteRepository {
  int activities = 0;
  @override
  Future<InviteOverview> activity() {
    activities++;
    return super.activity();
  }
}

class _Points implements wallet.PointsWalletRepository {
  int accountReads = 0;
  @override
  Future<wallet.PointsAccount> account() async {
    accountReads++;
    return const wallet.PointsAccount(
      totalBalance: 900,
      availableBalance: 900,
      heldBalance: 0,
      updatedAt: 'synthetic',
    );
  }

  @override
  Future<wallet.PointsLedgerPage> ledger(int page, {int size = 20}) async =>
      wallet.PointsLedgerPage(
        items: List.generate(
          12,
          (index) => wallet.PointsLedgerItem(
            id: index,
            type: 'SYNTHETIC',
            title: '合成$index',
            delta: 1,
            balanceAfter: 900,
            description: '合成说明',
            occurredAt: '2026-11-03',
          ),
        ),
        page: page,
        size: size,
        totalElements: 12,
        totalPages: 1,
      );
}
