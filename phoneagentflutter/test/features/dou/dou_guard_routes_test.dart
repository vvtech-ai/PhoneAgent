import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dou_resize_cycle.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/translation_access_providers.dart';
import 'package:phone_agent/app/update_install_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_detail_header.dart';
import 'package:phone_agent/core/design/native_page_header.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/features/app_update/data/preview_update_install_port.dart';
import 'package:phone_agent/features/app_update/presentation/controller/update_install_controller.dart';
import 'package:phone_agent/features/app_update/presentation/pages/update_install_route.dart';
import 'package:phone_agent/features/auth/domain/auth_session.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/auth/presentation/controller/session_controller.dart';
import 'package:phone_agent/features/auth/presentation/pages/auth_route.dart';
import 'package:phone_agent/features/translation/domain/translation_access.dart';
import 'package:phone_agent/features/translation/presentation/controller/translation_setup_controller.dart';
import 'package:phone_agent/features/translation/presentation/pages/translation_settings_route.dart';

const _division = Rect.fromLTWH(460, 0, 40, 675);
const _launch = (
  app: PreviewUpdateInstallPort.app,
  release: PreviewUpdateInstallPort.release,
);

class _Store implements SessionStore {
  @override
  Future<AuthSession?> read() async => null;
  @override
  Future<void> write(AuthSession session) async {}
  @override
  Future<void> clear() async {}
}

class _Session extends SessionController {
  _Session(SessionState value, {this.cleaning = false}) : super(_Store()) {
    state = value;
  }
  final bool cleaning;
  int retries = 0;
  @override
  bool get invalidationCleanupRunning => cleaning;
  @override
  Future<void> restore() async {
    retries++;
  }

  @override
  Future<void> retryInvalidation() async {
    retries++;
  }
}

class _Install extends UpdateInstallController {
  _Install()
    : super(
        app: _launch.app,
        release: _launch.release,
        port: PreviewUpdateInstallPort(UpdateInstallScenario.normal),
        isCurrent: () => true,
      );
  int restores = 0, downloads = 0;
  @override
  Future<void> restore() async {
    restores++;
  }

  @override
  Future<void> primary() async {
    downloads++;
  }
}

Future<GlobalKey<NavigatorState>> _open(
  WidgetTester tester,
  ProviderContainer container,
  Widget page, {
  required bool dou,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(960, 675);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: navigator,
        builder: (context, child) => DouLayoutScope(
          data: DouLayoutData(
            enabled: dou,
            regions: const [
              DouReservedRegion(
                id: 'division',
                kind: DouRegionKind.division,
                rect: _division,
              ),
            ],
          ),
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
        home: const Scaffold(body: Text('合成入口')),
      ),
    ),
  );
  navigator.currentState!.push<void>(MaterialPageRoute(builder: (_) => page));
  await tester.pumpAndSettle();
  if (dou) await douResizeCycle(tester, label: page.runtimeType.toString());
  return navigator;
}

void _avoidsDivision(WidgetTester tester, Finder target) {
  expect(tester.getRect(target).overlaps(_division), isFalse);
}

void main() {
  for (final blocked in [false, true]) {
    for (final dou in [false, true]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('auth guard blocked=$blocked DOU=$dou scale=$scale', (
          tester,
        ) async {
          final session = _Session(
            blocked
                ? const SessionState(
                    SessionPhase.signedIn,
                    businessBlocked: true,
                    invalidationReason: SessionInvalidationReason.expired,
                  )
                : const SessionState(SessionPhase.restoreFailed),
          );
          final container = ProviderContainer(
            overrides: [sessionControllerProvider.overrideWith((_) => session)],
          );
          addTearDown(container.dispose);
          await _open(
            tester,
            container,
            const AuthRoute(),
            dou: dou,
            scale: scale,
          );
          final message = find.text(
            blocked ? '登录状态已失效，请完成退出登录' : '无法读取登录状态，请重试',
          );
          final retry = find.text(blocked ? '重试退出' : '重试');
          if (dou) {
            _avoidsDivision(tester, message);
            _avoidsDivision(
              tester,
              find.ancestor(of: retry, matching: find.byType(TextButton)),
            );
          } else {
            expect(tester.getCenter(message).dx, 480);
          }
          await tester.tap(retry);
          await tester.pump();
          expect(session.retries, 1);
          expect(
            session.state.phase,
            blocked ? SessionPhase.signedIn : SessionPhase.restoreFailed,
          );
          expect(session.state.businessBlocked, blocked);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('blocked cleanup stays disabled in DOU partition', (
    tester,
  ) async {
    final session = _Session(
      const SessionState(
        SessionPhase.signedIn,
        businessBlocked: true,
        invalidationReason: SessionInvalidationReason.expired,
      ),
      cleaning: true,
    );
    final container = ProviderContainer(
      overrides: [sessionControllerProvider.overrideWith((_) => session)],
    );
    addTearDown(container.dispose);
    await _open(tester, container, const AuthRoute(), dou: true);
    final button = find.widgetWithText(TextButton, '重试退出');
    _avoidsDivision(tester, button);
    expect(tester.widget<TextButton>(button).onPressed, isNull);
    await tester.tap(button);
    expect(session.retries, 0);
  });

  for (final dou in [false, true]) {
    testWidgets('translation rejected settings DOU=$dou retains guarded back', (
      tester,
    ) async {
      final setup = TranslationSetupController();
      addTearDown(setup.dispose);
      final container = ProviderContainer(
        overrides: [
          translationAccessProvider.overrideWithValue(
            const TranslationAccess(countryIso: 'CN', forced: false),
          ),
        ],
      );
      addTearDown(container.dispose);
      final original = setup.state;
      await _open(
        tester,
        container,
        TranslationSettingsRoute(controller: setup),
        dou: dou,
      );
      final message = find.text('当前位置为中国；国内 SIP 翻译暂不迁移');
      if (dou) {
        _avoidsDivision(tester, message);
        _avoidsDivision(tester, find.text('海外实时翻译'));
        _avoidsDivision(tester, find.byTooltip('返回'));
      } else {
        expect(find.byType(NativeDetailHeader), findsOneWidget);
        expect(tester.getTopLeft(find.text('海外实时翻译')).dx, 46);
      }
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
        const Color(0xFFFBFCFD),
      );
      expect(setup.state, same(original));
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.text('合成入口'), findsOneWidget);
      expect(find.byType(TranslationSettingsRoute), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'update changed account DOU=$dou stops business and keeps back',
      (tester) async {
        final epoch = StateProvider<int>((_) => 1);
        final install = _Install();
        final container = ProviderContainer(
          overrides: [
            loginEpochProvider.overrideWith((ref) => ref.watch(epoch)),
            updateInstallProvider(_launch).overrideWith((_) => install),
          ],
        );
        addTearDown(container.dispose);
        await _open(
          tester,
          container,
          const UpdateInstallRoute(launch: _launch),
          dou: dou,
        );
        expect(install.restores, 1);
        container.read(epoch.notifier).state = 2;
        await tester.pumpAndSettle();
        final message = find.text('请返回后重新进入');
        if (dou) {
          _avoidsDivision(tester, message);
          _avoidsDivision(tester, find.text('会话已变化'));
          _avoidsDivision(tester, find.byTooltip('返回'));
        } else {
          expect(find.byType(NativePageAppBar), findsOneWidget);
          expect(tester.getCenter(message).dx, 480);
        }
        expect(install.restores, 1);
        expect(install.downloads, 0);
        expect(find.text('下载并安装'), findsNothing);
        await tester.tap(find.byTooltip('返回'));
        await tester.pumpAndSettle();
        expect(find.text('合成入口'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
