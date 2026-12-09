import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/business_providers.dart';
import '../../../../app/diagnostics_providers.dart';
import '../../../../core/diagnostics/diagnostic_event.dart';
import '../../../../core/widgets/route_provider_scope.dart';
import '../../../call_models/domain/call_models.dart';
import '../../../call_models/presentation/pages/call_model_sheet.dart';
import '../../data/habit_model_prompt_store.dart';
import '../controller/habit_providers.dart';
import 'habit_surface.dart';

final habitModelCatalogProvider = FutureProvider.autoDispose<CallModelCatalog>((
  ref,
) {
  ref.watch(loginEpochProvider);
  return ref.watch(callModelRepositoryProvider).load();
});

final habitModelPromptStorageProvider = Provider<HabitModelPromptStore>(
  (_) => const AppHabitModelPromptStore(),
);

Future<void> showHabitSupportedModels(BuildContext context, WidgetRef ref) =>
    _showSupportedModels(context, ref);

Future<void> _showSupportedModels(
  BuildContext context,
  WidgetRef ref, {
  VoidCallback? onAutomaticShown,
}) async {
  final owner = ref.read(habitOwnerProvider);
  if (owner.isEmpty || ModalRoute.isCurrentOf(context) != true) return;
  var recorded = false;
  final container = ProviderScope.containerOf(context);
  final choose = await showHabitBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    builder: (_) => RouteProviderScope(
      container: container,
      child: Consumer(
        builder: (dialog, ref, _) {
          if (ref.watch(habitOwnerProvider) != owner) {
            return _HabitModelSupportSheet(message: '账号已切换');
          }
          final state = ref.watch(habitModelCatalogProvider);
          final models =
              state.asData?.value.models
                  .where((item) => item.supportsContactSpeakingHabits)
                  .toList() ??
              const <CallModel>[];
          final canChoose = models.any((item) => item.available);
          if (onAutomaticShown != null && !recorded && state.asData != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!recorded &&
                  dialog.mounted &&
                  ModalRoute.isCurrentOf(dialog) == true &&
                  ref.read(habitOwnerProvider) == owner) {
                recorded = true;
                onAutomaticShown();
              }
            });
          }
          return _HabitModelSupportSheet(
            models: models,
            message: state.isLoading
                ? '正在获取支持模型…'
                : state.hasError
                ? '暂时无法获取支持模型'
                : models.isEmpty
                ? '暂无支持模型'
                : null,
            secondaryLabel: state.hasError
                ? '重试'
                : canChoose
                ? '去选择模型'
                : null,
            onSecondary: state.hasError
                ? () => ref.invalidate(habitModelCatalogProvider)
                : () => Navigator.pop(dialog, true),
          );
        },
      ),
    ),
  );
  if (!context.mounted ||
      ref.read(habitOwnerProvider) != owner ||
      choose != true) {
    return;
  }
  await CallModelSheet.open(context, supportsSpeakingHabitsOnly: true);
  if (context.mounted && ref.read(habitOwnerProvider) == owner) {
    ref.invalidate(habitModelCatalogProvider);
  }
}

class _HabitModelSupportSheet extends StatelessWidget {
  const _HabitModelSupportSheet({
    this.message,
    this.models = const [],
    this.secondaryLabel,
    this.onSecondary,
  });

  final String? message, secondaryLabel;
  final List<CallModel> models;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: const Text(
              '当前支持模型',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message ?? '使用以下模型通话时，AI 会应用已学习的说话习惯。',
            style: const TextStyle(
              color: habitMuted,
              fontSize: 15,
              height: 1.5,
            ),
          ),
          if (message == null) ...[
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, model) in models.indexed) ...[
                      if (index != 0)
                        const Divider(height: 1, color: Color(0xffe4e7eb)),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        child: Text(
                          model.available
                              ? model.name
                              : '${model.name} · 当前账号不可选',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          HabitButton('知道了', onPressed: () => Navigator.pop(context)),
          if (secondaryLabel case final label?) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: onSecondary,
              style: TextButton.styleFrom(foregroundColor: habitBlue),
              child: Text(label),
            ),
          ],
        ],
      ),
    ),
  );
}

final habitPromptDiagnosticsProvider = Provider<DiagnosticSink>(
  (ref) =>
      (event) => ref.read(diagnosticJournalProvider).record(event),
);

class HabitModelSupportNotice extends ConsumerStatefulWidget {
  const HabitModelSupportNotice({super.key});

  @override
  ConsumerState<HabitModelSupportNotice> createState() =>
      _HabitModelSupportNoticeState();
}

class _HabitModelSupportNoticeState
    extends ConsumerState<HabitModelSupportNotice> {
  String? _finishedOwner;
  bool _checking = false;

  Future<void> _promptIfNeeded(String owner) async {
    if (!mounted ||
        ModalRoute.isCurrentOf(context) != true ||
        ref.read(habitOwnerProvider) != owner ||
        _finishedOwner == owner ||
        _checking) {
      return;
    }
    _checking = true;
    final store = ref.read(habitModelPromptStorageProvider);
    final sink = ref.read(habitPromptDiagnosticsProvider);
    void log(DiagnosticHabitPromptStage stage, DiagnosticResult result) {
      if (!mounted || ref.read(habitOwnerProvider) != owner) return;
      emitDiagnostic(
        sink,
        DiagnosticEvent(
          operation: DiagnosticOperation.habitSupportPrompt,
          habitPromptStage: stage,
          result: result,
        ),
      );
    }

    Future<void> saveShown() async {
      try {
        await store.markShown(owner);
      } catch (_) {
        log(
          DiagnosticHabitPromptStage.markerWriteFailed,
          DiagnosticResult.failed,
        );
      }
    }

    try {
      final bool shown;
      try {
        shown = await store.wasShown(owner);
      } catch (_) {
        if (mounted && ref.read(habitOwnerProvider) == owner) {
          _finishedOwner = owner;
          log(
            DiagnosticHabitPromptStage.markerReadFailed,
            DiagnosticResult.failed,
          );
        }
        return;
      }
      if (!mounted || ref.read(habitOwnerProvider) != owner) return;
      if (shown) {
        _finishedOwner = owner;
        log(
          DiagnosticHabitPromptStage.markerPresent,
          DiagnosticResult.received,
        );
        return;
      }
      log(DiagnosticHabitPromptStage.markerMissing, DiagnosticResult.received);
      if (ModalRoute.isCurrentOf(context) != true) {
        log(
          DiagnosticHabitPromptStage.routeCovered,
          DiagnosticResult.cancelled,
        );
        return;
      }
      final latest = ref.read(habitModelCatalogProvider).asData?.value.current;
      if (latest == null || latest.supportsContactSpeakingHabits) {
        log(
          DiagnosticHabitPromptStage.modelChanged,
          DiagnosticResult.cancelled,
        );
        return;
      }
      await _showSupportedModels(
        context,
        ref,
        onAutomaticShown: () {
          _finishedOwner = owner;
          log(DiagnosticHabitPromptStage.shown, DiagnosticResult.succeeded);
          unawaited(saveShown());
        },
      );
    } finally {
      _checking = false;
      if (mounted && ref.read(habitOwnerProvider) != owner) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(habitOwnerProvider);
    if (owner.isEmpty) return const SizedBox.shrink();
    final state = ref.watch(habitModelCatalogProvider);
    if (state.isLoading) return const SizedBox.shrink();
    if (state.hasError) {
      return HabitCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('暂时无法获取支持模型'),
            TextButton(
              onPressed: () => ref.invalidate(habitModelCatalogProvider),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    final model = state.asData?.value.current;
    if (model == null || model.supportsContactSpeakingHabits) {
      return const SizedBox.shrink();
    }
    if (ModalRoute.isCurrentOf(context) == true &&
        !_checking &&
        _finishedOwner != owner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_promptIfNeeded(owner));
      });
    }
    const copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('当前模型暂不应用说话习惯', style: TextStyle(fontWeight: FontWeight.w700)),
        Text('仍可继续学习', style: TextStyle(color: habitMuted)),
      ],
    );
    final action = TextButton(
      style: TextButton.styleFrom(foregroundColor: habitBlue),
      onPressed: () => showHabitSupportedModels(context, ref),
      child: const Text('查看支持模型'),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xffeaf0f6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [copy, action],
                  )
                : Row(
                    children: [
                      const Expanded(child: copy),
                      action,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
