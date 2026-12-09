import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/business_providers.dart';
import '../../../../app/drama_voice_settings_providers.dart';
import '../controller/drama_voice_entry_policy.dart';
import 'drama_voice_settings_page.dart';
import '../../../../core/design/native_page_header.dart';

class DramaVoiceSettingsRoute extends ConsumerWidget {
  const DramaVoiceSettingsRoute({
    super.key,
    required this.modelId,
    required this.epoch,
    this.trainingVoiceId,
  });
  final String modelId;
  final int? epoch;
  final String? trainingVoiceId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(loginEpochProvider) != epoch) {
      return Scaffold(
        appBar: NativePageAppBar(
          title: '声音设置',
          textScaler: MediaQuery.textScalerOf(context),
        ),
        body: const Center(child: Text('登录状态已变化，请返回后重新进入')),
      );
    }
    return DramaVoiceSettingsPage(
      controller: ref.watch(
        dramaVoiceSettingsProvider((
          modelId: modelId,
          trainingVoiceId: trainingVoiceId,
        )),
      ),
    );
  }
}

Future<bool> openDramaVoiceSettings(
  BuildContext context,
  WidgetRef ref,
  String modelId, {
  String? trainingVoiceId,
}) async {
  if (!context.mounted) return false;
  final epoch = ref.read(loginEpochProvider);
  if (trainingVoiceId != null) {
    final clone = await ref.read(cloneVoiceRepositoryProvider).load(modelId);
    if (!context.mounted ||
        ref.read(loginEpochProvider) != epoch ||
        ModalRoute.isCurrentOf(context) != true ||
        clone.modelId != modelId ||
        !clone.canConfigureProfessionalVoice ||
        clone.currentAssetId != trainingVoiceId) {
      return false;
    }
  } else {
    final state = ref.read(callModelControllerProvider);
    if (!canConfigureDramaClone(state) || state.voiceProvider != modelId) {
      return false;
    }
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => DramaVoiceSettingsRoute(
        modelId: modelId,
        trainingVoiceId: trainingVoiceId,
        epoch: epoch,
      ),
    ),
  );
  return true;
}
