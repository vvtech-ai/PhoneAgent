import '../../call_models/domain/call_models.dart';

/// Professional training follows the currently published model capability.
bool isChatCloneModel(CallModel model) =>
    model.available && model.supportsProfessionalVoiceClone;
