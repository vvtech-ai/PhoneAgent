import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/audio/focused_pcm_capture.dart';
import '../core/network/account_session.dart';
import '../features/conversation/data/voice/device_pcm_capture.dart';
import '../features/conversation/data/voice/device_pcm_output.dart';
import '../features/conversation/data/voice/task_tts_playback.dart';
import '../features/conversation/data/voice/task_tts_session.dart';
import '../features/conversation/data/voice/task_voice_endpoint.dart';
import '../features/conversation/domain/tools/conversation_permission.dart';
import '../features/auth/presentation/controller/auth_providers.dart';
import '../features/voice_clone/data/chat_clone_media.dart';
import '../features/voice_clone/data/local_chat_clone_recordings.dart';
import '../features/voice_clone/data/question_audio_cache.dart';
import '../features/voice_clone/data/api_chat_clone_questions.dart';
import '../features/voice_clone/data/api_professional_clone.dart';
import '../features/voice_clone/domain/clone_generation_id.dart';
import '../features/voice_clone/data/focused_clone_preview_player.dart';
import '../features/voice_clone/data/plugin_clone_preview_player.dart';
import '../features/voice_clone/domain/chat_clone_ports.dart';
import '../features/voice_clone/domain/chat_clone_session.dart';
import '../features/voice_clone/presentation/controller/chat_clone_controller.dart';
import 'app_providers.dart';
import 'audio_focus_providers.dart';
import 'agent_context_providers.dart';
import 'business_providers.dart';
import 'certified_recording_providers.dart';
import 'conversation_providers.dart';
import 'task_voice_settings_providers.dart';
import 'task_voice_transport_providers.dart';

class ChatCloneRuntime {
  ChatCloneRuntime(this.controller, this.media, this.submissionResult);
  final ChatCloneController controller;
  final ChatCloneMedia media;
  final ProfessionalCloneTraining? Function() submissionResult;
}

final professionalQuestionAudioCacheProvider = Provider<QuestionAudioCache>(
  (ref) => QuestionAudioCache(() async {
    final root = await getApplicationCacheDirectory();
    return Directory('${root.path}/professional_question_audio');
  }),
);

final currentProfessionalTrainingProvider = FutureProvider.autoDispose
    .family<ProfessionalCloneTraining?, String>(
      (ref, modelId) =>
          ApiProfessionalClone(ref.watch(accountApiProvider)).current(modelId),
    );

typedef ChatCloneTarget = ({
  String modelId,
  ProfessionalCloneTraining training,
});

final professionalCloneRecordingsProvider = FutureProvider.autoDispose
    .family<LocalChatCloneRecordings, String>((ref, trainingId) async {
      final accountId = ref.watch(currentAccountIdProvider);
      if (accountId.isEmpty) throw const ChatCloneFailure('请先登录');
      final root = await getApplicationSupportDirectory();
      return LocalChatCloneRecordings(
        root: Directory('${root.path}/professional_clone/$trainingId'),
        accountId: accountId,
      );
    });

Future<ChatCloneDraft?> restoreProfessionalCloneDraft(
  LocalChatCloneRecordings recordings,
  ProfessionalCloneTraining training,
) async {
  final draft = await recordings.restoreDraft();
  if (draft == null || !training.acceptsDraft(draft)) return null;
  final clips = draft.clips.where(training.acceptsClip).toList(growable: false);
  if (clips.isEmpty && training.certificationBindingId != null) return null;
  if (training.status == ProfessionalCloneStatus.failed &&
      clips.length != draft.bank.questions.length) {
    return null;
  }
  return ChatCloneDraft(draft.bank, clips);
}

Future<ProfessionalCloneTraining> submitProfessionalCloneDraft({
  required ApiProfessionalClone flow,
  required ProfessionalCloneTraining training,
  required ChatCloneSubmission submission,
  required LocalChatCloneRecordings recordings,
  required bool Function() isCurrent,
}) async {
  var operationId = await recordings.readSubmissionOperation();
  if (!isCurrent()) throw const ChatCloneFailure('会话已变化');
  if (operationId != null) {
    final latest = await flow.read(submission.modelId, training.id);
    if (!isCurrent()) throw const ChatCloneFailure('会话已变化');
    if (latest.status == ProfessionalCloneStatus.training ||
        latest.status == ProfessionalCloneStatus.ready) {
      return latest;
    }
    if (latest.status == ProfessionalCloneStatus.failed &&
        latest.matchesSubmission(operationId)) {
      operationId = null;
    }
  }
  if (operationId == null) {
    operationId = cloneGenerationId();
    await recordings.saveSubmissionOperation(operationId);
  }
  if (!isCurrent()) throw const ChatCloneFailure('会话已变化');
  ProfessionalCloneTraining result;
  try {
    result = await flow.submit(training, operationId, submission, (clip) async {
      final audio = await recordings.readClip(clip);
      if (!isCurrent()) throw const ChatCloneFailure('会话已变化');
      return audio;
    });
  } on ApiFailure catch (error) {
    if (error != ApiFailure.network || !isCurrent()) rethrow;
    result = await flow.read(submission.modelId, training.id);
    // A previous failed batch does not settle this submission's network error.
    if (!isCurrent() ||
        result.status == ProfessionalCloneStatus.recording ||
        result.status == ProfessionalCloneStatus.certificationRequired ||
        (result.status == ProfessionalCloneStatus.failed &&
            !result.matchesSubmission(operationId))) {
      rethrow;
    }
  }
  if (result.status == ProfessionalCloneStatus.certificationRequired ||
      result.status == ProfessionalCloneStatus.recording) {
    throw const ChatCloneFailure('训练未受理，请重新进入核对当前状态');
  }
  return result;
}

final chatCloneRuntimeProvider = FutureProvider.autoDispose
    .family<ChatCloneRuntime, ChatCloneTarget>((ref, target) async {
      final (:modelId, :training) = target;
      final epoch = ref.watch(loginEpochProvider);
      final sessionOwner = ref.read(sessionControllerProvider.notifier);
      final store = ref.watch(
        professionalCloneRecordingsProvider(training.id).future,
      );
      final api = ref.watch(accountApiProvider);
      final focus = ref.watch(audioPlaybackFocusProvider);
      final permissions = ref.watch(conversationPermissionSourceProvider);
      final flow = ApiProfessionalClone(api);
      final certification = ref.watch(certifiedRecordingRepositoryProvider);
      final base = ref.watch(appConfigProvider).runtimeApiBaseUri;
      final transport = ref.watch(taskVoiceTransportProvider);
      final voice = ref.watch(taskVoiceControllerProvider.notifier);
      var closed = false;
      ChatCloneController? controller;
      ChatCloneMedia? media;
      LocalChatCloneRecordings? recordings;
      ref.onDispose(() {
        closed = true;
        if (controller != null) {
          final active = controller;
          unawaited(() async {
            try {
              await active.close();
              if (sessionOwner.identityEpoch != epoch) {
                await recordings?.discardSession();
              }
            } catch (_) {
              // Native stop may transiently fail; make one bounded release retry.
              try {
                await active.close();
              } catch (_) {
                /* Not a success fact. */
              }
            } finally {
              active.dispose();
            }
          }());
        }
      });
      bool current() => !closed && epoch == ref.read(loginEpochProvider);
      recordings = await store;
      if (!current()) throw const ChatCloneFailure('会话已变化');
      final recorder = ChatCloneRecorder(
        recordings: recordings,
        onLevel: (level) => controller?.updateInputLevel(level),
        onInterrupted: () {
          final active = controller;
          if (active != null) unawaited(active.pause());
        },
        createCapture: () =>
            FocusedPcmCapture(DevicePcmCapture(), focus, isCurrent: current),
      );
      final player = FocusedClonePreviewPlayer(
        PluginClonePreviewPlayer(),
        focus,
        isCurrent: current,
        owner: 'chat-clone-preview',
      );
      media = ChatCloneMedia(
        recordings: recordings,
        preview: player,
        questionAudioCache: ref.watch(professionalQuestionAudioCacheProvider),
        createPlayback: () async => TaskTtsPlayback(
          tts: TaskTtsSession(connector: transport.open),
          output: DevicePcmOutput(),
          focus: focus,
          isCurrent: current,
        ),
        promptConfiguration: () async {
          if (base == null) throw const ChatCloneFailure('语音服务暂不可用');
          await voice.load();
          if (!current()) throw const ChatCloneFailure('会话已变化');
          final snapshot = ref.read(taskVoiceControllerProvider);
          if (!snapshot.ready || snapshot.voice.speaker.isEmpty) {
            throw const ChatCloneFailure('提问音色读取失败，请重试');
          }
          return (
            endpoint: TaskVoiceEndpoint.tts(base),
            modelId: snapshot.voice.modelId,
            speaker: snapshot.voice.speaker,
          );
        },
      );
      ProfessionalCloneTraining? submittedTraining;
      controller = ChatCloneController(
        modelId: modelId,
        isCurrent: current,
        sameBatchReplaySupported: true,
        professional: true,
        comparisonBindingId: training.comparisonBindingId,
        ports: ChatClonePorts(
          clearPrevious: recordings.clearPrevious,
          loadQuestions: (model) async {
            final bank = await ApiChatCloneQuestions(api)
                .load(model, trainingId: training.id);
            if (bank.questions.length != 8 ||
                bank.id != training.bankId ||
                bank.version != training.version) {
              throw const ChatCloneFailure('专业训练题库不可用，请重新进入');
            }
            return bank;
          },
          restoreDraft: () =>
              restoreProfessionalCloneDraft(recordings!, training),
          saveBank: recordings.saveBank,
          playQuestion: media.playQuestion,
          stopPlayback: media.stopPlayback,
          requestMicrophone: () async {
            final existing = await permissions.resolve(
              ConversationPermission.microphone,
              request: false,
            );
            if (!current()) return false;
            if (existing == PermissionGrant.granted) return true;
            final result = await permissions.resolve(
              ConversationPermission.microphone,
              request: true,
            );
            if (result == PermissionGrant.blocked) {
              throw const ChatCloneFailure('请在系统设置中开启麦克风权限');
            }
            if (result != PermissionGrant.granted) {
              throw const ChatCloneFailure('未获得麦克风权限，无法录音');
            }
            return false; // Permission UI requires a new press after authorization.
          },
          startRecording: recorder.startRecording,
          finishRecording: recorder.finishRecording,
          cancelRecording: recorder.cancelRecording,
          saveClip: recordings.saveClip,
          compareVoiceprint: (clip) async {
            final reference = (await certification.read()).recording;
            if (reference == null || !training.matchesRecording(reference)) {
              throw const ChatCloneFailure('本机认证录音不可用，请返回重新认证');
            }
            final answer = await recordings!.readClip(clip);
            if (!current()) throw const ChatCloneFailure('会话已变化');
            return flow.compareVoiceprint(training, reference, clip, answer);
          },
          generate: (submission) async {
            submittedTraining = await submitProfessionalCloneDraft(
              flow: flow,
              training: training,
              submission: submission,
              recordings: recordings!,
              isCurrent: current,
            );
            // The parent owns the accepted submission's server status.
            return ChatCloneGenerationResult.succeeded;
          },
          discardSession: recordings.discardSession,
        ),
      );
      ref.onDispose(() => unawaited(player.close().catchError((Object _) {})));
      await controller.restore();
      if (!current()) throw const ChatCloneFailure('会话已变化');
      return ChatCloneRuntime(controller, media, () => submittedTraining);
    });
