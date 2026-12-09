import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/app_providers.dart';
import 'package:phone_agent/app/diy_skill_providers.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/features/auth/domain/auth_session.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/auth/presentation/controller/session_controller.dart';
import 'package:phone_agent/features/conversation/data/drafts/secure_task_draft_repository.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_draft_storage.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_library_page.dart';

import '../../support/synthetic_account_api.dart';

void main() {
  testWidgets('saved DIY draft survives task storage access after Use', (
    tester,
  ) async {
    // Model the Android plugin's migration of legacy keys when an encrypted
    // store is accessed. The ordinary plugin mock ignores Android options.
    final legacy = <String, String>{};
    final encrypted = <String, String>{};
    final taskStorage = SecureTaskDraftRepository([
      'dev',
      'synthetic-account',
      'synthetic-task',
    ]);
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      final args = call.arguments as Map;
      final key = args['key'] as String;
      // The host plugin selects macOS/Linux options via dart:io Platform.
      // Model Android using the actual production stores' Android options.
      final options = key.startsWith('diy_skill_draft.')
          ? diySkillDraftStorage.aOptions.toMap()
          : taskStorage.storage.aOptions.toMap();
      final useEncrypted = options['encryptedSharedPreferences'] == 'true';
      if (useEncrypted) {
        encrypted.addAll(legacy);
        legacy.clear();
      }
      final values = useEncrypted ? encrypted : legacy;
      switch (call.method) {
        case 'read':
          return values[key];
        case 'write':
          values[key] = args['value'] as String;
          return null;
        case 'delete':
          values.remove(key);
          return null;
        default:
          throw StateError('Unexpected storage method ${call.method}');
      }
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
    });
    final fixture = SyntheticAccountApi();
    addTearDown(() {
      fixture.api.close();
      expect(fixture.requests, isEmpty);
    });
    final session = SessionController(_SessionStore());
    await session.restore();
    var uses = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig.parse(
              environment: 'dev',
              apiBaseUrl: 'https://example.test/',
            ),
          ),
          sessionControllerProvider.overrideWith((_) => session),
          diySkillsProvider.overrideWith(
            (_) async => [
              const DiySkill(
                id: 'meeting',
                version: 2,
                name: '会议通知',
                rules: '通知参会人',
                opening: '需要通知谁？',
                automaticOpening: true,
                showOnHome: false,
              ),
            ],
          ),
          diySkillRepositoryProvider.overrideWithValue(
            DiySkillRepository(fixture.api),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final selected = await Navigator.of(context).push<Object>(
                    MaterialPageRoute(
                      builder: (_) => DiySkillLibraryPage(
                        ownerEpoch: session.identityEpoch,
                      ),
                    ),
                  );
                  if (selected != null) {
                    uses++;
                    await taskStorage.read();
                  }
                },
                child: const Text('打开技能库'),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).hitTestable());
      await tester.pumpAndSettle();
    }

    await tap('打开技能库');
    await tap('＋ 创建 Skill');
    await tester.enterText(find.byType(TextField).first, '测试草稿内容');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tap('保留草稿');
    expect(find.text('继续编辑未保存的草稿'), findsOneWidget);
    await tap('编辑');
    expect(find.text('先处理未保存的草稿'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    await tap('使用');
    expect(uses, 1);
    await tap('打开技能库');
    expect(find.text('继续编辑未保存的草稿'), findsOneWidget);
    await tap('继续编辑未保存的草稿');
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '测试草稿内容',
    );
  });
}

class _SessionStore implements SessionStore {
  @override
  Future<AuthSession?> read() async => const AuthSession(
    accountId: 'synthetic-account',
    phone: '13800000000',
    accessToken: 'synthetic-token',
  );
  @override
  Future<void> clear() async {}
  @override
  Future<void> write(AuthSession session) async {}
}
