import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/design/dou/dou_dock_preference.dart';
import '../core/design/dou/dou_layout_scope.dart';
import '../core/storage/app_local_storage.dart';
import '../features/auth/presentation/controller/auth_providers.dart';
import 'app_providers.dart';
import 'business_providers.dart';

final douDockPreferenceStorageProvider = Provider<FlutterSecureStorage>(
  (_) => const AppLocalStorage(
    preference: true,
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  ),
);

final douDockPreferenceControllerProvider =
    Provider.autoDispose<DouDockPreferenceController?>((ref) {
      ref.watch(loginEpochProvider);
      final accountId = ref.watch(
        sessionControllerProvider.select((state) => state.session?.accountId),
      );
      if (accountId == null || accountId.isEmpty) return null;
      final config = ref.watch(appConfigProvider);
      final controller = DouDockPreferenceController([
        config.environment?.name ?? '',
        '${config.apiBaseUri}',
        accountId,
      ], storage: ref.watch(douDockPreferenceStorageProvider));
      ref.onDispose(controller.dispose);
      unawaited(controller.load());
      return controller;
    });

/// Reads no account or storage state outside the qualified DOU layout path.
class DouDockPreferenceHost extends ConsumerWidget {
  const DouDockPreferenceHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = DouLayoutScope.dataOf(context).enabled
        ? ref.watch(douDockPreferenceControllerProvider)
        : null;
    // Qualification and account readiness change the notifier, never the
    // navigator's ancestry. The legacy path still reads no business providers.
    return DouDockPreferenceScope(controller: controller, child: child);
  }
}
