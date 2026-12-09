import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/native_clone_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/data/preview_clone_flow.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_creation.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_flow_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_flow_preview_page.dart';

import 'clone_flow_controller_test.dart' as fixture;

Future<void> tap(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> open(WidgetTester tester, CloneFlowScenario scenario) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => CloneFlowPreviewPage(scenario: scenario),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tap(tester, 'Open');
}

Future<void> submit(WidgetTester tester) async {
  await tester.tap(find.byType(CloneCheckRow));
  await tester.pumpAndSettle();
  await tap(tester, '开始认证');
  await tap(tester, '填入合成测试数据');
  await tap(tester, '开始人脸跟读认证');
}

Future<void> openQuickResult(
  WidgetTester tester,
  PreviewCloneFlow ports, {
  required Future<bool> Function(BuildContext) continueTraining,
  VoidCallback? onPublishedExit,
  CloneCreationStart start = CloneCreationStart.authentication,
  CloneCandidateRepository? candidates,
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  final controller = fixture.flow(ports, start: start, candidates: candidates);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => CloneFlowPage(
                  controller: controller,
                  preview: true,
                  onContinueProfessional: continueTraining,
                  onPublishedExit: onPublishedExit,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tap(tester, 'Open');
  if (start == CloneCreationStart.authentication) {
    await fixture.submit(controller);
    await tester.pumpAndSettle();
  }
  expect(find.text('声音克隆'), findsOneWidget);
  expect(find.text('你的快速克隆声音已完成'), findsOneWidget);
}

class _CandidateWithoutGrant extends PreviewFlowCandidates {
  _CandidateWithoutGrant(super.flow);

  @override
  Future<CloneGeneratedCandidate> fromVerification(
    String modelId,
    String attemptId,
    String requestId,
  ) async {
    final result = await super.fromVerification(modelId, attemptId, requestId);
    return CloneGeneratedCandidate(result.candidate);
  }
}

class _PublishedQuickCandidate extends PreviewFlowCandidates {
  _PublishedQuickCandidate(super.flow);

  @override
  Future<CloneGeneratedCandidate> fromVerification(
    String modelId,
    String attemptId,
    String requestId,
  ) async {
    final result = await super.fromVerification(modelId, attemptId, requestId);
    return CloneGeneratedCandidate(
      CloneCandidate(
        id: result.candidate.id,
        modelId: modelId,
        status: CloneCandidateStatus.confirmed,
        source: CloneCandidateSource.verification,
        billing: CloneBillingStatus.charged,
        providerAssetId: 'published-quick',
      ),
      recording: result.recording,
    );
  }
}

class _DelayedRecordingSave extends PreviewCloneFlow {
  final saveResult = Completer<void>();

  @override
  Future<void> save(CloneRecordingGrant grant) => saveResult.future;
}

final saveOption = find.byKey(const Key('clone-save-recording'));

Future<void> toggleSave(WidgetTester tester) async {
  await tester.ensureVisible(saveOption);
  await tester.pumpAndSettle();
  await tester.tap(saveOption);
  await tester.pumpAndSettle();
}

Future<void> goBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('published quick result saves recording separately on finish', (
    tester,
  ) async {
    final ports = PreviewCloneFlow();
    var exits = 0;
    await openQuickResult(
      tester,
      ports,
      candidates: _PublishedQuickCandidate(ports),
      continueTraining: (_) async => false,
      onPublishedExit: () => exits++,
    );
    expect(find.text('设为默认声音'), findsNothing);
    await tap(tester, '完成');
    expect(find.text('Open'), findsOneWidget);
    expect((ports.saves, ports.restores, ports.confirms), (1, 0, 0));
    expect(exits, 1);
  });

  testWidgets('leaving published quick result does not change selected voice', (
    tester,
  ) async {
    final ports = PreviewCloneFlow();
    await openQuickResult(
      tester,
      ports,
      candidates: _PublishedQuickCandidate(ports),
      continueTraining: (_) async => false,
    );
    await goBack(tester);
    await tap(tester, '不保存，离开');
    expect(find.text('Open'), findsOneWidget);
    expect((ports.saves, ports.restores, ports.confirms), (0, 0, 0));
  });

  for (final (width, scale, stacked) in [
    (320.0, 1.0, true),
    (480.0, 1.0, false),
    (480.0, 1.6, true),
  ]) {
    testWidgets('save recording actions at width $width and scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await openQuickResult(
        tester,
        PreviewCloneFlow(),
        continueTraining: (_) async => false,
        textScaler: TextScaler.linear(scale),
      );
      await goBack(tester);

      expect(find.text('保存认证录音？'), findsOneWidget);
      final dismiss = tester.getRect(find.widgetWithText(TextButton, '不保存，离开'));
      final confirm = tester.getRect(
        find.widgetWithText(TextButton, '同意保存并离开'),
      );
      expect(dismiss.width, confirm.width);
      if (stacked) {
        expect(dismiss.left, confirm.left);
        expect(dismiss.bottom, lessThan(confirm.top));
      } else {
        expect(dismiss.top, confirm.top);
        expect(dismiss.right, lessThan(confirm.left));
      }
    });
  }

  testWidgets('quick result unchecked back offers a return to the checkbox', (
    tester,
  ) async {
    final ports = PreviewCloneFlow();
    await openQuickResult(tester, ports, continueTraining: (_) async => false);
    await toggleSave(tester);
    await goBack(tester);
    expect(find.text('不保存认证录音？'), findsOneWidget);
    await tap(tester, '返回');
    final option = tester.widget<CloneCheckRow>(saveOption);
    expect(option.checked, isFalse);
    expect(option.focusNode!.hasFocus, isTrue);
    expect(ports.restores, 0);
    await goBack(tester);
    await tap(tester, '确定');
    expect(find.text('Open'), findsOneWidget);
    expect(ports.restores, 1);
    expect(ports.saves, 0);
    expect(ports.confirms, 0);
  });

  testWidgets('quick result unchecked finish asks before leaving', (
    tester,
  ) async {
    final ports = PreviewCloneFlow();
    await openQuickResult(tester, ports, continueTraining: (_) async => false);
    await toggleSave(tester);
    await tap(tester, '完成');
    expect(find.text('不保存认证录音？'), findsOneWidget);
    expect(
      find.text(
        '不保存不影响使用当前声音。若本机没有其他可用的认证录音，之后进行专业训练时，需重新认证，并按训练价格支付费用。',
      ),
      findsOneWidget,
    );
    await tap(tester, '确定');
    expect(find.text('Open'), findsOneWidget);
    expect((ports.saves, ports.restores, ports.confirms), (0, 1, 0));
  });

  for (final action in ['默认勾选返回', '重新勾选返回', '默认勾选完成']) {
    testWidgets('quick result saves before exit: $action', (tester) async {
      final ports = PreviewCloneFlow();
      await openQuickResult(
        tester,
        ports,
        continueTraining: (_) async => false,
      );
      if (action == '重新勾选返回') {
        await toggleSave(tester);
        await toggleSave(tester);
      }
      if (action == '默认勾选完成') {
        await tap(tester, '完成');
      } else {
        await goBack(tester);
      }
      if (action == '默认勾选返回') {
        expect(find.text('保存认证录音？'), findsOneWidget);
        expect((ports.saves, ports.restores), (0, 0));
        await tap(tester, '同意保存并离开');
      }
      expect(find.text('Open'), findsOneWidget);
      expect((ports.saves, ports.restores, ports.confirms), (1, 1, 0));
    });
  }

  testWidgets('quick result unchecked training shows a toast in place', (
    tester,
  ) async {
    final ports = PreviewCloneFlow();
    var opened = false;
    await openQuickResult(
      tester,
      ports,
      continueTraining: (_) async => opened = true,
    );
    await toggleSave(tester);
    await tap(tester, '进行专业声音训练');
    expect(find.text('请先同意保存认证录音。'), findsOneWidget);
    expect(find.text('你的快速克隆声音已完成'), findsOneWidget);
    expect(opened, isFalse);
    expect((ports.saves, ports.restores), (0, 0));
  });

  testWidgets('quick result saves once across training retry and rapid taps', (
    tester,
  ) async {
    final ports = PreviewCloneFlow(CloneFlowScenario.saveFailure);
    final firstAttempt = Completer<bool>();
    var trainingOpens = 0;
    await openQuickResult(
      tester,
      ports,
      continueTraining: (_) {
        expect(ports.saves, 2);
        trainingOpens++;
        return trainingOpens == 1 ? firstAttempt.future : Future.value(true);
      },
    );
    await tap(tester, '进行专业声音训练');
    expect(find.textContaining('认证录音保存失败'), findsOneWidget);
    expect(trainingOpens, 0);
    expect(ports.restores, 0);

    await tap(tester, '进行专业声音训练');
    await tap(tester, '进行专业声音训练');
    expect(trainingOpens, 1);
    firstAttempt.complete(false);
    await tester.pumpAndSettle();
    expect(saveOption, findsNothing);
    expect(find.text('你的快速克隆声音已完成'), findsOneWidget);
    await tap(tester, '进行专业声音训练');
    expect(trainingOpens, 2);
    expect(ports.restores, 1);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets(
    'quick result hides the consent row while saving and restores it on failure',
    (tester) async {
      final ports = _DelayedRecordingSave();
      await openQuickResult(
        tester,
        ports,
        continueTraining: (_) async => false,
      );
      await toggleSave(tester);
      await toggleSave(tester);
      final option = tester.widget<CloneCheckRow>(saveOption);
      expect(option.checked, isTrue);
      expect(option.onChanged, isNotNull);
      final finish = find.text('完成');
      await tester.ensureVisible(finish);
      await tester.tap(finish);
      await tester.pumpAndSettle();
      expect(saveOption, findsNothing);
      expect(find.text(option.label), findsNothing);

      ports.saveResult.completeError(StateError('mock save error'));
      await tester.pumpAndSettle();
      final restored = tester.widget<CloneCheckRow>(saveOption);
      expect(restored.checked, isTrue);
      expect(restored.onChanged, isNotNull);
      expect(find.textContaining('认证录音保存失败'), findsOneWidget);
    },
  );

  testWidgets('quick result from an existing recording skips saving', (
    tester,
  ) async {
    final ports = PreviewCloneFlow();
    await openQuickResult(
      tester,
      ports,
      start: CloneCreationStart.savedRecording,
      continueTraining: (_) async => true,
    );
    expect(saveOption, findsNothing);
    await tap(tester, '进行专业声音训练');
    expect(find.text('Open'), findsOneWidget);
    expect((ports.saves, ports.confirms), (0, 0));
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'quick result shows the Demo action order at text scale $scale',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 680);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final ports = PreviewCloneFlow();
        await openQuickResult(
          tester,
          ports,
          continueTraining: (_) async => false,
          textScaler: TextScaler.linear(scale),
        );
        expect(find.text('试听'), findsNothing);
        expect(find.text('设为默认声音'), findsNothing);
        final training = find.text('进行专业声音训练').last;
        final finish = find.text('完成');
        final rerecord = find.widgetWithText(TextButton, '重新录制');
        await tester.scrollUntilVisible(rerecord, 120);
        expect(
          tester.getBottomLeft(training).dy,
          lessThan(tester.getTopLeft(finish).dy),
        );
        expect(
          tester.getBottomLeft(finish).dy,
          lessThan(tester.getTopLeft(rerecord).dy),
        );
        expect(tester.getCenter(rerecord).dx, tester.getCenter(finish).dx);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'quick rerecord requires fresh authentication even with saved audio',
    (tester) async {
      final ports = PreviewCloneFlow();
      await openQuickResult(
        tester,
        ports,
        start: CloneCreationStart.savedRecording,
        continueTraining: (_) async => false,
      );
      await tap(tester, '重新录制');
      expect(find.text('确认重新录制？'), findsOneWidget);
      await tap(tester, '取消');
      expect(ports.candidates.fromSaved, 1);
      await tap(tester, '重新录制');
      await tap(tester, '继续重新录制');
      expect(find.text('开始认证'), findsOneWidget);
      expect(find.text('你的快速克隆声音已完成'), findsNothing);
      expect(
        (ports.candidates.fromSaved, ports.verification.initializes),
        (1, 0),
      );

      await goBack(tester);
      expect(find.text('你的快速克隆声音已完成'), findsOneWidget);
      expect(ports.candidates.fromSaved, 1);

      await tap(tester, '重新录制');
      await tap(tester, '继续重新录制');
      await submit(tester);
      expect(find.text('你的快速克隆声音已完成'), findsOneWidget);
      expect(
        (ports.candidates.fromSaved, ports.verification.initializes),
        (1, 1),
      );
      expect(ports.candidates.fromVerified, 1);
      expect(ports.clears, 0);
    },
  );

  testWidgets(
    'quick result hides saving when it has neither recording nor grant',
    (tester) async {
      final ports = PreviewCloneFlow()..hasRecording = false;
      await openQuickResult(
        tester,
        ports,
        candidates: _CandidateWithoutGrant(ports),
        continueTraining: (_) async => true,
      );
      expect(saveOption, findsNothing);
      await tap(tester, '进行专业声音训练');
      expect(find.text('你的快速克隆声音已完成'), findsOneWidget);
      expect(find.text('请先保存认证录音'), findsOneWidget);
      expect(ports.saves, 0);
    },
  );

  testWidgets('quick result rechecks local recording on return from training', (
    tester,
  ) async {
    final ports = PreviewCloneFlow();
    await openQuickResult(
      tester,
      ports,
      start: CloneCreationStart.savedRecording,
      continueTraining: (_) async {
        ports.hasRecording = false;
        return false;
      },
    );
    expect(saveOption, findsNothing);
    await tap(tester, '进行专业声音训练');
    expect(find.text('你的快速克隆声音已完成'), findsOneWidget);
    expect(saveOption, findsNothing);
    expect(ports.saves, 0);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
      'shared production flow, cancel back/rerecord, confirm at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 720);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await open(tester, CloneFlowScenario.success);
        await submit(tester);
        expect(find.text('声音克隆已完成'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('确认返回？'), findsOneWidget);
        await tester.tapAt(const Offset(8, 8));
        await tester.pumpAndSettle();
        expect(find.text('确认返回？'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('确认返回？'), findsOneWidget);
        await tap(tester, '继续完成');
        await tap(tester, '重新录制');
        await tap(tester, '取消');
        await tap(tester, '设为默认声音');
        expect(find.text('演练已确认，真实音色未改变'), findsOneWidget);
        await tap(tester, '完成并返回');
        expect(find.text('Open'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('unknown confirmation exposes sync, not another submit', (
    tester,
  ) async {
    await open(tester, CloneFlowScenario.confirmationUnknown);
    await submit(tester);
    await tap(tester, '设为默认声音');
    expect(find.text('同步本次状态'), findsNothing);
    expect(find.text('音色状态尚未同步，请稍后重试'), findsOneWidget);
    await tap(tester, '设为默认声音');
    expect(find.text('演练已确认，真实音色未改变'), findsOneWidget);
  });
  testWidgets('recording retry remains separate from confirmed success', (
    tester,
  ) async {
    await open(tester, CloneFlowScenario.saveFailure);
    await submit(tester);
    await tap(tester, '设为默认声音');
    expect(find.text('演练已确认，真实音色未改变'), findsOneWidget);
    await tap(tester, '仅重试保存认证录音');
    expect(find.text('仅重试保存认证录音'), findsNothing);
  });
}
