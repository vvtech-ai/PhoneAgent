import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/app_providers.dart';
import 'package:phone_agent/app/audio_focus_providers.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/chat_clone_providers.dart';
import 'package:phone_agent/app/task_voice_settings_providers.dart';
import 'package:phone_agent/app/task_voice_transport_providers.dart';
import 'package:phone_agent/core/audio/audio_playback_focus.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/features/auth/data/secure_session_store.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/conversation/data/voice/signed_voice_socket.dart';
import 'package:phone_agent/features/conversation/data/voice/voice_socket.dart';
import 'package:phone_agent/features/settings/data/api_task_voice_store.dart';
import 'package:phone_agent/features/voice_clone/data/api_professional_clone.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart';
import 'package:phone_agent/features/voice_clone/data/question_audio_cache.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_controller.dart';

import '../../support/synthetic_account_api.dart';
import '../conversation/voice/voice_socket_fake.dart';

const _target = (
  modelId: 'model',
  training: ProfessionalCloneTraining(
    'training',
    ProfessionalCloneStatus.recording,
    'bank',
    'v1',
    certificationBindingId: 'certification',
  ),
);

final _questions = {
  'modelId': _target.modelId,
  'questionBankId': 'bank',
  'version': 'v1',
  'minDurationSeconds': 5,
  'maxDurationSeconds': 60,
  'maxTotalAudioBytes': 5242880,
  'questions': [
    for (var number = 1; number <= 8; number++)
      {
        'questionId': 'q$number',
        'sequenceNo': number,
        'title': '第$number题',
        'text': '问题 $number',
      },
  ],
};

class _PromptTransport extends Fake implements SignedVoiceSocket {
  final _sockets = <int, Completer<VoiceSocketFake>>{};
  int openCount = 0;

  Future<VoiceSocketFake> socket(int number) =>
      _slot(number).future.timeout(const Duration(seconds: 2));

  Completer<VoiceSocketFake> _slot(int number) =>
      _sockets.putIfAbsent(number, Completer<VoiceSocketFake>.new);

  @override
  Future<VoiceSocket> open(Uri endpoint) async {
    final socket = VoiceSocketFake();
    _slot(++openCount).complete(socket);
    return socket;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const output = MethodChannel('phone_agent/pcm_output');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Completer<void> catalogResponse;
  late Completer<void> selectionResponse;
  late bool catalogFails;
  late int catalogReads;
  late String selectedSpeaker;
  late ProviderContainer container;
  late LocalChatCloneRecordings recordings;
  late _PromptTransport transport;
  late ChatCloneController controller;
  late List<String> outputCalls;
  late List<int> playedPcm;
  late Directory root;
  Completer<void>? playbackGate, playStarted;

  Future<void> openTraining(String accountId) async {
    recordings = LocalChatCloneRecordings(root: root, accountId: accountId);
    final wire = SyntheticAccountApi(
      credentials: AccountCredentials(accountId, 'synthetic', 1),
    );
    wire.beforeResponse = (request) async {
      if (request.uri.path == '/${ApiTaskVoiceStore.path}') {
        if (request.method == 'PUT') {
          await selectionResponse.future;
          selectedSpeaker = (request.data as Map)['voiceCode'] as String;
        } else {
          catalogReads++;
          await catalogResponse.future;
        }
        wire.data = catalogFails
            ? <String, Object?>{}
            : {
                'modelId': 'task-tts',
                'selectedVoice': selectedSpeaker,
                'defaultVoice': 'Andre',
                'voices': [
                  {'voice': 'Andre', 'displayName': 'Andre'},
                  {'voice': 'Maia', 'displayName': 'Maia'},
                ],
              };
      } else {
        wire.data = _questions;
      }
    };
    addTearDown(wire.api.close);
    container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(
          AppConfig.parse(
            environment: 'dev',
            apiBaseUrl: 'https://example.test/',
            runtimeApiBaseUrl: 'https://runtime.test/',
          ),
        ),
        sessionStoreProvider.overrideWithValue(
          const UnconfiguredSessionStore(),
        ),
        accountApiProvider.overrideWithValue(wire.api),
        audioPlaybackFocusProvider.overrideWithValue(AudioPlaybackFocus()),
        taskVoiceTransportProvider.overrideWithValue(transport),
        professionalCloneRecordingsProvider.overrideWith((_, _) => recordings),
        professionalQuestionAudioCacheProvider.overrideWithValue(
          QuestionAudioCache(
            () async => Directory('${root.path}/question-audio'),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final provider = chatCloneRuntimeProvider(_target);
    container.listen(provider, (_, _) {});
    controller = (await container.read(provider.future)).controller;
    addTearDown(controller.close);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('clone-prompt-');
    addTearDown(() => root.delete(recursive: true));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    outputCalls = [];
    playedPcm = [];
    playbackGate = null;
    playStarted = null;
    messenger.setMockMethodCallHandler(output, (call) async {
      outputCalls.add(call.method);
      if (call.method == 'play') {
        playedPcm.addAll((call.arguments as Map)['bytes'] as Uint8List);
        final signal = playStarted;
        if (signal != null && !signal.isCompleted) signal.complete();
        await playbackGate?.future;
      }
      return true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(output, null);
      debugDefaultTargetPlatformOverride = null;
    });

    catalogResponse = Completer<void>();
    selectionResponse = Completer<void>();
    catalogFails = false;
    catalogReads = 0;
    selectedSpeaker = 'Andre';
    addTearDown(() {
      if (!catalogResponse.isCompleted) catalogResponse.complete();
      if (!selectionResponse.isCompleted) selectionResponse.complete();
    });

    transport = _PromptTransport();
    await openTraining('a');
  });

  Future<void> waitForFirstPrompt() async {
    final speaking = Completer<void>();
    final unsubscribe = controller.addListener((state) {
      if (state.phase == ChatClonePhase.speaking && !speaking.isCompleted) {
        speaking.complete();
      }
    });
    try {
      await speaking.future.timeout(const Duration(seconds: 2));
      await pumpEventQueue();
    } finally {
      unsubscribe();
    }
  }

  Future<VoiceSocketFake> startPrompt(
    int number, {
    String speaker = 'Andre',
    int question = 1,
    String? resolvedVoice,
  }) async {
    final socket = await transport.socket(number);
    socket.emit('{"type":"ready"}');
    await pumpEventQueue();
    final syntheses = socket.sent
        .map((message) => jsonDecode(message as String) as Map<String, dynamic>)
        .where((message) => message['type'] == 'synthesize');
    expect(syntheses, [
      allOf(
        containsPair('text', '问题 $question'),
        containsPair('speaker', speaker),
      ),
    ]);
    if (resolvedVoice != null) {
      socket.emit(
        jsonEncode({
          'type': 'started',
          'generation': syntheses.single['generation'],
          'modelId': 'task-tts',
          'voiceCode': resolvedVoice,
        }),
      );
    }
    socket.emit(Uint8List.fromList(List.generate(640, (i) => i % 256)));
    return socket;
  }

  Future<void> finishPrompt(VoiceSocketFake socket, {int question = 1}) async {
    final ready = Completer<void>();
    final remove = controller.addListener((state) {
      if (state.phase == ChatClonePhase.ready && !ready.isCompleted) {
        ready.complete();
      }
    });
    socket.emit('{"type":"complete"}');
    try {
      await ready.future.timeout(const Duration(seconds: 2));
    } finally {
      remove();
    }
    expect(outputCalls, containsAllInOrder(['start', 'play', 'stop']));
    expect(controller.state.phase, ChatClonePhase.ready);
    expect(controller.state.questionIndex, question - 1);
  }

  test('first prompt waits for the initial account voice read', () async {
    final starting = controller.start();
    await waitForFirstPrompt();

    expect(controller.state.question?.id, 'q1');
    expect(controller.state.error, isEmpty);
    expect(transport.openCount, 0);
    expect(catalogReads, 1);
    await controller.beginHold();
    expect(controller.state.phase, ChatClonePhase.speaking);

    catalogResponse.complete();
    await finishPrompt(await startPrompt(1));
    await starting;
    expect(catalogReads, 1);
  });

  test('failed account voice read can retry the same question', () async {
    catalogFails = true;
    final starting = controller.start();
    await waitForFirstPrompt();
    catalogResponse.complete();
    await starting;

    expect(controller.state.error, '提问音色读取失败，请重试');
    expect(transport.openCount, 0);
    expect(catalogReads, 1);

    catalogFails = false;
    final replaying = controller.replay();
    await finishPrompt(await startPrompt(1));
    await replaying;
    expect(catalogReads, 2);
  });

  test('leaving while the account voice loads never starts TTS', () async {
    final starting = controller.start();
    await waitForFirstPrompt();
    expect(controller.state.error, isEmpty);

    await controller.close();
    catalogResponse.complete();
    await starting;

    expect(transport.openCount, 0);
    expect(outputCalls, isEmpty);
  });

  test('the next prompt waits for an in-flight account voice save', () async {
    catalogResponse.complete();
    final starting = controller.start();
    await finishPrompt(await startPrompt(1));
    await starting;

    final voices = container.read(taskVoiceControllerProvider);
    final account = container.read(taskVoiceControllerProvider.notifier);
    final saving = account.select(
      voices.voices.singleWhere((voice) => voice.speaker == 'Maia'),
    );
    final replaying = controller.replay();
    await waitForFirstPrompt();
    expect(transport.openCount, 1);

    selectionResponse.complete();
    await saving;
    await finishPrompt(await startPrompt(2, speaker: 'Maia'));
    await replaying;
  });

  test('a change finishes the current prompt and a restored draft uses the new voice', () async {
    catalogResponse.complete();
    final starting = controller.start();
    final first = await startPrompt(1, resolvedVoice: 'Andre');
    final voices = container.read(taskVoiceControllerProvider);
    final account = container.read(taskVoiceControllerProvider.notifier);
    selectionResponse.complete();
    await account.select(
      voices.voices.singleWhere((voice) => voice.speaker == 'Maia'),
    );
    expect(first.closes, 0);
    expect(controller.state.phase, ChatClonePhase.speaking);
    await finishPrompt(first);
    await starting;

    final replaying = controller.replay();
    await finishPrompt(await startPrompt(2, speaker: 'Maia'));
    await replaying;

    final clip = await recordings.stage('q1', Uint8List(32 * 5100));
    await recordings.saveClip(
      clip.withComparisonProof('proof', 'certification'),
    );
    await controller.close();
    final provider = chatCloneRuntimeProvider(_target);
    container.invalidate(provider);
    controller = (await container.read(provider.future)).controller;
    addTearDown(controller.close);
    expect(controller.state.questionIndex, 1);
    expect(controller.state.phase, ChatClonePhase.paused);

    final resuming = controller.resume();
    await finishPrompt(
      await startPrompt(3, speaker: 'Maia', question: 2),
      question: 2,
    );
    await resuming;
  });

  test('the original audio serves another account and recording waits for playback', () async {
    catalogResponse.complete();
    final initial = controller.start();
    await finishPrompt(await startPrompt(1, resolvedVoice: 'Andre'));
    await initial;
    final original = List<int>.of(playedPcm);
    expect(original.any((sample) => sample != 0), isTrue);
    await controller.close();
    await openTraining('other-account');

    playedPcm.clear();
    final gate = playbackGate = Completer<void>();
    final started = playStarted = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    final restarted = controller.start();
    await started.future.timeout(const Duration(seconds: 2));
    expect(transport.openCount, 1);
    await controller.beginHold();
    expect(controller.state.phase, ChatClonePhase.speaking);

    gate.complete();
    await restarted;
    expect(controller.state.phase, ChatClonePhase.ready);
    expect(playedPcm, original);
  });

  for (final unverifiedVoice in [null, 'Maia']) {
    test('unverified audio ($unverifiedVoice) does not become a hit', () async {
      catalogResponse.complete();
      final initial = controller.start();
      await finishPrompt(await startPrompt(1, resolvedVoice: unverifiedVoice));
      await initial;

      final replaying = controller.replay();
      await finishPrompt(await startPrompt(2, resolvedVoice: 'Andre'));
      await replaying;
      await controller.replay();
      expect(controller.state.phase, ChatClonePhase.ready);
      expect(transport.openCount, 2);
    });
  }

  test('leaving during verified synthesis discards partial audio', () async {
    catalogResponse.complete();
    final initial = controller.start();
    final first = await startPrompt(1, resolvedVoice: 'Andre');
    final started = playStarted = Completer<void>();
    first.emit(Uint8List(24000));
    await started.future.timeout(const Duration(seconds: 2));
    await controller.pause();
    await initial;
    expect(controller.state.phase, ChatClonePhase.paused);

    final resuming = controller.resume();
    await finishPrompt(await startPrompt(2, resolvedVoice: 'Andre'));
    await resuming;
  });
}
