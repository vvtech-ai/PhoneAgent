import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/controller/auth_providers.dart';
import '../features/call_models/data/api_drama_voice_settings.dart';
import '../features/call_models/presentation/controller/drama_voice_entry_policy.dart';
import '../features/call_models/presentation/controller/drama_voice_settings_controller.dart';
import '../features/voice_clone/data/focused_clone_preview_player.dart';
import '../features/voice_clone/data/plugin_clone_preview_player.dart';
import 'audio_focus_providers.dart';
import 'business_providers.dart';

final dramaVoiceSettingsProvider = ChangeNotifierProvider.autoDispose
    .family<
      DramaVoiceSettingsController,
      ({String modelId, String? trainingVoiceId})
    >((ref, target) {
      final modelId = target.modelId;
      final epoch = ref.watch(loginEpochProvider);
      final session = ref.read(sessionControllerProvider.notifier);
      final owner = session.credentials;
      final initial = ref.read(callModelControllerProvider).clone;
      final clones = ref.watch(cloneVoiceRepositoryProvider);
      var closed = false;
      bool current() =>
          !closed &&
          owner != null &&
          owner.sameLogin(session.credentials) &&
          epoch == ref.read(loginEpochProvider) &&
          (target.trainingVoiceId != null ||
              (canConfigureDramaClone(ref.read(callModelControllerProvider)) &&
                  ref.read(callModelControllerProvider).voiceProvider ==
                      modelId &&
                  identical(
                    initial,
                    ref.read(callModelControllerProvider).clone,
                  )));
      final controller = DramaVoiceSettingsController(
        repository: ApiDramaVoiceSettings(ref.watch(accountApiProvider)),
        player: FocusedClonePreviewPlayer(
          PluginClonePreviewPlayer(),
          ref.watch(audioPlaybackFocusProvider),
          isCurrent: current,
          owner: 'drama-settings-preview',
        ),
        modelId: modelId,
        isCurrent: current,
        checkAvailable: () async {
          final clone = await clones.load(modelId);
          return current() &&
              clone.canConfigureProfessionalVoice &&
              clone.currentAssetId ==
                  (target.trainingVoiceId ?? initial?.currentAssetId);
        },
      );
      ref.onDispose(() => closed = true);
      ref.listen(callModelControllerProvider, (_, __) {
        if (!current()) controller.invalidate();
      });
      return controller;
    });
