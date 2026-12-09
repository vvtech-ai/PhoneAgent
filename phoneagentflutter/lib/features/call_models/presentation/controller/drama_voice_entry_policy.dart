import 'call_model_controller.dart';
import '../../../voice_clone/domain/chat_clone_model.dart';

bool canShowStandaloneProfessionalTraining(
  CallModelState state, {
  required bool hasCloneCreationAction,
}) {
  final model = state.voiceModel;
  if (model == null || !isChatCloneModel(model)) return false;
  // For these models, the ordinary creation action opens the method picker.
  return !hasCloneCreationAction || state.showsCloneCreation == false;
}

bool canConfigureDramaClone(CallModelState s) =>
    s.voiceModel != null &&
    isChatCloneModel(s.voiceModel!) &&
    s.clone?.modelId == s.voiceModel!.id &&
    s.clone?.canConfigureProfessionalVoice == true &&
    s.clone?.candidateReady != true &&
    !s.loading &&
    !s.saving &&
    !s.voiceLoading &&
    !s.voiceSaving &&
    !s.cloneLoading &&
    !s.cloneNeedsRefresh &&
    s.cloneError.isEmpty &&
    s.voiceError.isEmpty;
