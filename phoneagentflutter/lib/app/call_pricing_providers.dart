import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/account_session.dart';
import '../features/auth/presentation/controller/auth_providers.dart';
import '../features/call_models/domain/call_models.dart';
import 'business_providers.dart';
import 'task_call_model_providers.dart';

/// 只合并在途目录读取，不长期缓存价格，也不改变全局模型选择。
final callPriceReaderProvider = Provider.autoDispose
    .family<Future<CallModel> Function(), String>((ref, sessionId) {
      ref.watch(loginEpochProvider);
      final session = ref.read(sessionControllerProvider.notifier);
      final owner = session.credentials;
      if (owner == null) throw ApiFailure.signedOut;
      final repository = ref.watch(callModelRepositoryProvider);
      ref.watch(callModelControllerProvider.notifier);
      final task = ref.watch(taskCallModelSourceProvider(sessionId));
      var active = true;
      ref.onDispose(() => active = false);
      CallModel? selected() {
        final state = ref.read(callModelControllerProvider);
        return state.loading || state.saving
            ? null
            : task.resolve(state.catalog);
      }

      Future<CallModelCatalog>? pending;
      return () async {
        if (!active || !owner.sameLogin(session.credentials)) {
          throw ApiFailure.sessionChanged;
        }
        final before = selected();
        if (before == null) throw ApiFailure.unavailable;
        final identity = task.selectionIdentity(
          ref.read(callModelControllerProvider.notifier).selectionRevision,
        );
        final response = pending ??= repository.load();
        try {
          final catalog = await response;
          if (!active || !owner.sameLogin(session.credentials)) {
            throw ApiFailure.sessionChanged;
          }
          if (selected()?.id != before.id ||
              task.selectionIdentity(
                    ref
                        .read(callModelControllerProvider.notifier)
                        .selectionRevision,
                  ) !=
                  identity) {
            throw ApiFailure.unavailable;
          }
          final model = catalog.models
              .where((m) => m.id == before.id)
              .firstOrNull;
          if (model == null || !model.available || model.price?.valid != true) {
            throw ApiFailure.unavailable;
          }
          return model;
        } finally {
          if (identical(pending, response)) pending = null;
        }
      };
    });
