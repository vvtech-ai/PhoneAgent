import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/business_providers.dart';
import '../../../call_models/domain/call_models.dart';
import '../../../voice_clone/domain/chat_clone_model.dart';
import '../../../voice_clone/presentation/pages/professional_clone_route.dart';
import '../../../../app/clone_readiness_provider.dart';
import '../../../../app/identity_providers.dart';
import '../../../../app/points_providers.dart';
import '../../../voice_clone/presentation/pages/clone_creation_route.dart';

/// Refresh the model actually visited, including a different model picked globally.
Future<void> openShellCloneFlow(
  BuildContext context,
  WidgetRef ref, {
  String? targetModelId,
  bool professionalOnly = false,
  bool pickModelFirst = false,
  Future<void> Function(CallModel)? onOpenVoices,
  required bool Function() isCurrent,
}) async {
  final owner = ref.read(loginEpochProvider);
  bool current() => isCurrent() && owner == ref.read(loginEpochProvider);
  String? completedModel;
  ProfessionalCloneExit? exit;
  final CallModel? selected;
  if (pickModelFirst) {
    selected = await openCloneCreation(
      context,
      returnSelectedProfessional: true,
      onModelStarted: (model) => completedModel = model,
    );
    if (!context.mounted ||
        !current() ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
  } else {
    final catalog = ref.read(callModelControllerProvider).catalog;
    selected = targetModelId == null
        ? catalog?.current
        : catalog?.models
              .where(
                (model) =>
                    model.id == targetModelId ||
                    model.capabilityProvider == targetModelId,
              )
              .firstOrNull;
  }
  if (selected case final CallModel model when isChatCloneModel(model)) {
    if (professionalOnly) {
      exit = await Navigator.of(context).push<ProfessionalCloneExit>(
        MaterialPageRoute(builder: (_) => ProfessionalCloneRoute(model: model)),
      );
      completedModel = model.id;
    } else {
      exit = await openCloneMethods(
        context,
        model: model,
        isCurrent: current,
        onModelStarted: (id) => completedModel = id,
      );
    }
  } else if (!professionalOnly && !pickModelFirst) {
    await openCloneCreation(
      context,
      targetModelId: targetModelId,
      onModelStarted: (model) => completedModel = model,
    );
  }
  if (!current() || completedModel == null) return;
  ref.invalidate(identityControllerProvider);
  ref.invalidate(cloneCatalogProvider);
  ref.read(pointsWalletControllerProvider.notifier).refresh();
  final controller = ref.read(callModelControllerProvider.notifier);
  await controller.load();
  if (!current()) return;
  final models = ref.read(callModelControllerProvider).catalog?.models;
  final target = models
      ?.where(
        (m) => m.id == completedModel || m.capabilityProvider == completedModel,
      )
      .firstOrNull;
  if (selected != null &&
      exit == ProfessionalCloneExit.voices &&
      onOpenVoices != null) {
    await onOpenVoices(target ?? selected);
  } else {
    await controller.loadVoices(target?.id ?? completedModel!);
  }
}
