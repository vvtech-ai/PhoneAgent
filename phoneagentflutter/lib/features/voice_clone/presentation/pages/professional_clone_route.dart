import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/business_providers.dart';
import '../../../../core/design/native_gradient_action.dart';
import '../../../auth/presentation/controller/auth_providers.dart';
import '../../data/professional_payment_store.dart';
import '../widgets/chat_clone_intro.dart';
import '../../../../app/certified_recording_providers.dart';
import '../../../../app/chat_clone_providers.dart';
import '../../../../app/clone_flow_providers.dart';
import '../../../../app/points_providers.dart';
import '../../../../app/commerce_providers.dart';
import '../widgets/clone_entry_membership_gate.dart';
import '../../../../core/design/native_confirmation_dialog.dart';
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/native_notice.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../../core/network/account_session.dart';
import '../../../call_models/domain/call_models.dart';
import '../../../call_models/presentation/pages/drama_voice_settings_route.dart';
import '../../../commerce/presentation/pages/membership_route.dart';
import '../widgets/professional_training_wait.dart';
import '../../data/api_professional_clone.dart';
import '../../domain/clone_creation.dart';
import '../../domain/clone_candidate.dart';
import '../../domain/clone_generation_id.dart';
import '../controller/clone_flow_presentation.dart';
import 'chat_clone_route.dart';
import 'clone_flow_page.dart';

/// Carries the exact payment request across checkout overlays owned by one selector.
class ProfessionalCheckout {
  PendingProfessionalPayment? _pending;
  final _shownCharges = <(int?, String)>{};
}

enum ProfessionalCloneExit { finished, voices }

class ProfessionalCloneRoute extends ConsumerStatefulWidget {
  const ProfessionalCloneRoute({
    super.key,
    required this.model,
    this.fromMethod = false,
    this.fromQuickResult = false,
    this.checkout,
    this.restartReady = false,
  });
  final CallModel model;
  final bool fromMethod, fromQuickResult, restartReady;
  final ProfessionalCheckout? checkout;

  @override
  ConsumerState<ProfessionalCloneRoute> createState() =>
      _ProfessionalCloneRouteState();
}

class _ProfessionalCloneRouteState
    extends ConsumerState<ProfessionalCloneRoute> {
  late final int? _owner = ref.read(loginEpochProvider);
  late final _api = ApiProfessionalClone(ref.read(accountApiProvider));
  ProfessionalCloneTraining? _training, _enrollment;
  late final _checkout = widget.checkout ?? ProfessionalCheckout();
  late final _payments = ProfessionalPaymentStore(
    '${ref.read(appConfigProvider).sdkApiBaseUri ?? ref.read(appConfigProvider).apiBaseUri}/'
    '${ref.read(sessionControllerProvider.notifier).credentials?.accountId}/$_modelId',
  );
  bool _busy = false, _initial = true, _awaitingUser = false;
  late bool _newRound = widget.restartReady;
  bool _missingReference = false;
  bool get _hasPendingPayment => _checkout._pending != null;
  String _error = '';
  Timer? _refresh;
  int _checks = 0;
  String? _openedSettingsFor;
  bool _settingsUnavailable = false;
  String? _unsavedCertificationAttempt;

  String get _modelId => widget.model.id;
  bool get _current => mounted && _owner == ref.read(loginEpochProvider);
  bool get _visible => _current && ModalRoute.isCurrentOf(context) == true;

  @override
  void initState() {
    super.initState();
    _owner;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_open()));
  }

  Future<void> _open() async {
    var resume = false;
    await _run(() async {
      _checkout._pending = await _payments.read();
      if (!_current) return;
      final restoringPayment = _hasPendingPayment;
      if (restoringPayment) await _resolvePayment();
      if (!_current) return;
      CertifiedCloneRecording? recording;
      Object? recordingError;
      if (!_hasPendingPayment) {
        try {
          recording = await _readLocalCertification();
        } catch (error) {
          recordingError = error;
        }
      }
      if (!_current) return;
      if (_training == null) {
        final result = await _api.current(_modelId, recording: recording);
        if (!_current) return;
        _publishTraining(result);
      }
      if (_hasPendingPayment) return;
      if (!restoringPayment &&
          widget.fromQuickResult &&
          _training?.status == ProfessionalCloneStatus.ready) {
        _newRound = true;
      }
      if (_newRound ||
          (_training?.status != ProfessionalCloneStatus.ready &&
              _training?.status != ProfessionalCloneStatus.training)) {
        if (recordingError != null) throw recordingError;
        if (recording == null) {
          await _ensureRecording(recording);
        } else if (_resumable &&
            (widget.fromMethod ||
                widget.fromQuickResult ||
                _training?.status == ProfessionalCloneStatus.failed)) {
          resume = await _preparePaid(recording);
        }
      }
    }, '训练状态暂时无法读取，请重试');
    if (resume && _visible) await _collect();
  }

  Future<bool> _ensureRecording(CertifiedCloneRecording? local) async {
    if (local != null) return true;
    if (!await _checkMembership() || !mounted || !_current) return false;
    _newRound = true;
    _missingReference = true;
    if (_unsavedCertificationAttempt case final attempt?) {
      await _saveCertification(_enrollment!.id, attempt);
    } else {
      showNativeNotice(context, '本机没有可用的认证录音，请先认证');
      _enrollment ??= await _api.enroll(
        _modelId,
        replacesTrainingId: _training?.id,
      );
      if (_current) await _authenticate();
    }
    return _current && await _readLocalCertification() != null;
  }

  bool get _resumable =>
      !_newRound &&
      (_training?.status == ProfessionalCloneStatus.recording ||
          _training?.status == ProfessionalCloneStatus.failed);

  Future<void> _begin() async {
    var collect = false;
    await _run(() async {
      if (_hasPendingPayment) {
        if (await _resolvePayment()) {
          collect = await _preparePaid(await _readLocalCertification());
          return;
        }
        if (!_current || !_hasPendingPayment) return;
        final pending = _checkout._pending!;
        final recording = await _readLocalCertification();
        if (!mounted || !_current) return;
        if (recording == null) {
          showNativeNotice(context, '支付结果待确认，请稍后查询');
          return;
        }
        if (await _confirm(pending.quote, retry: true) &&
            await _submitPayment(pending)) {
          collect = await _preparePaid(await _readLocalCertification());
        }
        return;
      }
      final initial = await _readLocalCertification();
      if (!_current) return;
      if (!_newRound &&
          (_training == null ||
              initial != null && !_training!.matchesRecording(initial))) {
        final result = await _api.current(_modelId, recording: initial);
        if (!_current) return;
        _publishTraining(result);
      }
      if (!_current || !await _ensureRecording(initial)) return;
      final recording = initial ?? await _readLocalCertification();
      if (!_current || recording == null) return;
      if (_resumable) {
        collect = await _preparePaid(recording);
        return;
      }
      if (initial != null && !await _checkMembership()) return;
      if (!_current) return;
      final quote = await _api.quote(
        _modelId,
        recording,
        enrollmentId: _missingReference ? _enrollment?.id : null,
        replacesTrainingId: _training?.id,
      );
      if (!_current || !await _confirm(quote)) return;
      final currentRecording = await _readLocalCertification();
      if (!mounted || !_current) return;
      if (currentRecording?.audioSha256 != recording.audioSha256) {
        showNativeNotice(context, '认证录音已变化，请重新确认');
        return;
      }
      final pending = (quote: quote, operationId: cloneGenerationId());
      await _payments.save(pending);
      if (!_current) return;
      _checkout._pending = pending;
      if (await _submitPayment(pending)) {
        collect = await _preparePaid(await _readLocalCertification());
      }
    }, '训练暂未开始，请重试');
    if (collect && _visible) await _collect();
  }

  Future<bool> _checkMembership() => checkCloneEntryMembership(
    context,
    load: ref.read(commerceRepositoryProvider).membership,
    loadCatalog: ref.read(commerceRepositoryProvider).catalog,
    isCurrent: () => _current,
    upgrade: () async {
      if (mounted && _current) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const MembershipRoute()),
        );
      }
    },
  );

  Future<bool> _preparePaid(CertifiedCloneRecording? recording) async {
    if (!_resumable || !mounted || !_current) return false;
    if (recording == null) {
      showNativeNotice(context, '本机没有可用的认证录音，请先认证');
      return false;
    }
    final training = _training!;
    if (training.matchesRecording(recording)) return true;
    ProfessionalCloneTraining? updated;
    try {
      updated = await _api.bindReference(
        _modelId,
        training.id,
        recording,
        expectedBindingId: training.comparisonBindingId,
      );
    } catch (_) {
      if (!_current) return false;
      final latest = await _api.read(_modelId, training.id);
      if (!latest.matchesRecording(recording) ||
          latest.comparisonBindingId == training.comparisonBindingId) {
        rethrow;
      }
      updated = latest;
    }
    if (!mounted || !_current || updated == null) return false;
    if (updated.comparisonBindingId != training.comparisonBindingId) {
      final local = await ref.read(
        professionalCloneRecordingsProvider(training.id).future,
      );
      final hadAnswers = (await local.restoreDraft())?.clips.isNotEmpty == true;
      if (!mounted || !_current) return false;
      await local.discardSession();
      if (!mounted || !_current) return false;
      if (hadAnswers) showNativeNotice(context, '认证录音已更换，请从第一题重新录制');
    }
    _publishTraining(updated);
    return true;
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() operation, String error) async {
    if (!_current || _busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await operation();
    } catch (_) {
      if (_current) setState(() => _error = error);
    } finally {
      if (_current) {
        setState(() {
          _busy = false;
          _initial = false;
        });
      }
    }
  }

  Future<void> _load({bool reset = true}) async {
    if (_busy || !_current) return;
    if (reset) _checks = 0;
    final wasFailed = _training?.status == ProfessionalCloneStatus.failed;
    await _run(() async {
      final training = _training == null
          ? await _api.current(_modelId)
          : await _api.read(_modelId, _training!.id);
      if (_current) _publishTraining(training);
    }, '训练状态暂时无法读取，请重试');
    final training = _training;
    if (!wasFailed &&
        _visible &&
        !_newRound &&
        training != null &&
        training.status == ProfessionalCloneStatus.failed) {
      _showTrainingFailure(training);
      await _begin();
    }
  }

  void _openSettingsWhenReady() {
    final training = _training;
    if (_newRound ||
        _hasPendingPayment ||
        training == null ||
        training.status != ProfessionalCloneStatus.ready ||
        _openedSettingsFor == training.id) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          !_current ||
          ModalRoute.of(context)?.isCurrent != true ||
          _training?.id != training.id ||
          _training?.status != ProfessionalCloneStatus.ready ||
          _openedSettingsFor == training.id) {
        return;
      }
      _openedSettingsFor = training.id;
      if (_settingsUnavailable) setState(() => _settingsUnavailable = false);
      var opened = false;
      try {
        final voiceId = training.voiceId;
        if (voiceId != null) {
          opened = await openDramaVoiceSettings(
            context,
            ref,
            _modelId,
            trainingVoiceId: voiceId,
          );
        }
      } catch (_) {
        // The training is still ready. Allow the user to refresh the voice.
      }
      if (!_current || _training?.id != training.id) return;
      if (opened) {
        if (mounted && _visible) {
          Navigator.of(context).pop(ProfessionalCloneExit.voices);
        }
      } else {
        setState(() => _settingsUnavailable = true);
      }
    });
  }

  void _publishTraining(ProfessionalCloneTraining? training) {
    setState(() {
      _training = training;
      if (training?.replacementRequired == true) _newRound = true;
    });
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _refresh?.cancel();
    if (!_newRound &&
        _training?.status == ProfessionalCloneStatus.training &&
        _checks++ < 18) {
      _refresh = Timer(
        const Duration(seconds: 5),
        () => unawaited(_load(reset: false)),
      );
    }
  }

  Future<CertifiedCloneRecording?> _readLocalCertification() async =>
      (await ref.read(certifiedRecordingRepositoryProvider).read()).recording;

  Future<int> _balance() =>
      ref.read(pointsWalletControllerProvider.notifier).refreshBalance();

  Future<bool> _confirm(
    ProfessionalCloneQuote quote, {
    bool retry = false,
  }) async {
    if (quote.totalPoints > 0 && !retry) {
      final points = await _balance();
      if (!_current) return false;
      if (points < quote.totalPoints) {
        await _insufficient(quote.totalPoints, points);
        return false;
      }
    }
    if (!mounted || !_visible) return false;
    final retraining = !retry && await _hasCurrentProfessionalVoice();
    if (!mounted || !_visible) return false;
    final replacing = _newRound && _training != null;
    setState(() => _awaitingUser = true);
    try {
      final action = await showDialog<bool>(
        context: context,
        builder: (_) => NativeConfirmationDialog(
          title: retraining
              ? '重新进行专业声音训练？'
              : retry
              ? '继续确认专业训练支付'
              : '确认专业声音训练',
          message: retraining
              ? '本次训练需支付 ${quote.totalPoints} 积分，并从第一题重新开始。新声音完成前，当前声音仍可使用。'
              : replacing
              ? '开始新的专业训练需支付 ${quote.totalPoints} 积分。上次的答题进度不会带入，本次将从第一题开始。'
              : '本次专业训练需支付 ${quote.totalPoints} 积分。支付成功后开始答题。',
          confirmLabel: retraining
              ? '确认'
              : quote.totalPoints == 0
              ? '确认继续'
              : '确认支付',
        ),
      );
      return action == true && _visible;
    } finally {
      if (_current) setState(() => _awaitingUser = false);
    }
  }

  Future<bool> _hasCurrentProfessionalVoice() async {
    try {
      final clone = await ref.read(cloneVoiceRepositoryProvider).load(_modelId);
      return clone.modelId == _modelId &&
          clone.currentReady &&
          clone.professionalSettingsAvailable;
    } catch (_) {
      // The catalog is only used to choose the confirmation copy.
      return false;
    }
  }

  Future<void> _insufficient(int price, int? balance) async {
    if (!_visible) return;
    setState(() => _awaitingUser = true);
    try {
      final recharge = await showDialog<bool>(
        context: context,
        builder: (_) => NativeConfirmationDialog(
          title: '积分不足',
          message: balance == null
              ? '本次需要 $price 积分，当前可用积分不足。'
              : '本次需要 $price 积分，当前可用 $balance 积分。',
          dismissLabel: '暂不',
          confirmLabel: '去充值',
        ),
      );
      if (recharge != true || !mounted || !_visible) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => const MembershipRoute(openPointsPurchase: true),
        ),
      );
      if (_current) {
        await ref.read(pointsWalletControllerProvider.notifier).refresh();
      }
    } finally {
      if (_current) setState(() => _awaitingUser = false);
    }
  }

  Future<bool> _resolvePayment() async {
    final pending = _checkout._pending!;
    try {
      final result = await _api.purchaseResult(
        _modelId,
        pending.quote,
        pending.operationId,
      );
      if (!_current || result == null) return false;
      await _acceptPayment(pending, result.training, result.receipt);
      return _current;
    } on ApiCodeFailure catch (failure) {
      if (_current && (failure.code == 'PV0003' || failure.code == 'AC0001')) {
        await _clearPayment(pending);
        return false;
      }
      rethrow;
    }
  }

  Future<bool> _submitPayment(PendingProfessionalPayment pending) async {
    try {
      final purchase = await _api.purchase(
        _modelId,
        pending.quote,
        pending.operationId,
      );
      if (!_current) return false;
      await _acceptPayment(pending, purchase.training, purchase.receipt);
      return _current;
    } on ApiCodeFailure catch (failure) {
      if (!_current) return false;
      if (failure.code == 'PV0001') {
        await _clearPayment(pending);
        int? points;
        try {
          points = await _balance();
        } catch (_) {
          // The backend has already confirmed insufficient funds.
        }
        await _insufficient(pending.quote.totalPoints, points);
        return false;
      }
      if (const {
        'PV0002',
        'PV0003',
        'AC0001',
        'AC0003',
        'AC0005',
      }.contains(failure.code)) {
        await _clearPayment(pending);
        if (mounted && _current) {
          showNativeNotice(
            context,
            failure.code == 'PV0002' ? '训练报价已变化，请重新确认' : '支付未完成，请重试',
          );
        }
        return false;
      }
      rethrow;
    } catch (_) {
      if (mounted && _current) showNativeNotice(context, '支付结果待确认，请查询原订单');
      return false;
    }
  }

  Future<void> _clearPayment(PendingProfessionalPayment pending) async {
    await _payments.clear(pending.operationId);
    if (_checkout._pending?.operationId == pending.operationId) {
      _checkout._pending = null;
    }
  }

  Future<void> _acceptPayment(
    PendingProfessionalPayment pending,
    ProfessionalCloneTraining training,
    ProfessionalClonePurchaseReceipt? receipt,
  ) async {
    await _clearPayment(pending);
    if (!mounted || !_current) return;
    _newRound = false;
    _missingReference = false;
    _enrollment = null;
    _publishTraining(training);
    unawaited(ref.read(pointsWalletControllerProvider.notifier).refresh());
    if (receipt != null &&
        _checkout._shownCharges.add((_owner, receipt.transactionId))) {
      showNativeNotice(
        context,
        cloneChargeNotice(receipt.chargedPoints, receipt.remainingPoints),
        overlay: Navigator.of(context, rootNavigator: true).overlay,
      );
    }
  }

  Future<void> _authenticate() async {
    final training = _enrollment!;
    final launch = CloneCreationLaunch(
      CloneCreationModel(id: _modelId, name: widget.model.name),
      CloneCreationStart.authentication,
      professionalTrainingId: training.id,
      onProfessionalVerified: (attempt) async {
        final result = await _api.certify(_modelId, training.id, attempt);
        if (!_current) return;
        setState(() {
          _enrollment = result;
          _unsavedCertificationAttempt = attempt;
        });
        await _saveCertification(training.id, attempt);
      },
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Consumer(
          builder: (context, ref, _) {
            if (ref.watch(loginEpochProvider) != _owner) {
              return const Scaffold(body: Center(child: Text('账号已变化，请返回')));
            }
            ref.watch(cloneFlowProvider(launch));
            return CloneFlowPage(
              controller: ref.read(cloneFlowProvider(launch).notifier),
            );
          },
        ),
      ),
    );
  }

  Future<void> _saveCertification(String trainingId, String attemptId) async {
    while (_current) {
      try {
        final grant = await _api.requestRecordingGrant(trainingId, attemptId);
        if (_current) {
          await ref
              .read(certifiedRecordingRepositoryProvider)
              .saveLocally(grant);
          if (_current) _unsavedCertificationAttempt = null;
        }
        return;
      } catch (_) {
        if (!mounted || !_current) return;
        final retry = await showDialog<bool>(
          context: context,
          builder: (_) => const NativeConfirmationDialog(
            title: '认证录音保存失败',
            message: '认证已通过。保存录音后才能继续当前训练。',
            confirmLabel: '重试保存',
            dismissLabel: '暂不保存',
          ),
        );
        if (retry != true) return;
      }
    }
  }

  Future<void> _collect() async {
    var continueRetry = false;
    do {
      continueRetry = false;
      await _run(() async {
        final training = _training!;
        final submitted = await openChatClone(
          context,
          ref,
          _modelId,
          training,
          isCurrent: () => _current,
        );
        if (!mounted || !_current || submitted == null) return;
        _publishTraining(submitted);
        if (submitted.status == ProfessionalCloneStatus.failed) {
          _showTrainingFailure(submitted);
          final recording = await _readLocalCertification();
          continueRetry =
              recording != null && submitted.matchesRecording(recording);
        }
      }, '训练状态暂时无法读取，请重试');
    } while (continueRetry && _visible);
  }

  void _showTrainingFailure(ProfessionalCloneTraining training) {
    dismissNativeNotice(owner: this);
    showNativeNotice(
      context,
      training.userMessage ?? '生成音色失败，请重试',
      owner: this,
    );
  }

  void _startAnotherRound() {
    setState(() {
      _newRound = true;
      _error = '';
    });
    _refresh?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(loginEpochProvider) == _owner;
    ref.watch(accountApiProvider);
    ref.watch(certifiedRecordingRepositoryProvider);
    final status = _training?.status;
    if (current &&
        !_newRound &&
        status == ProfessionalCloneStatus.ready &&
        ModalRoute.isCurrentOf(context) == true) {
      _openSettingsWhenReady();
    }
    final trainingWait =
        current &&
        !_newRound &&
        !_hasPendingPayment &&
        status == ProfessionalCloneStatus.training;
    final loading = _initial || _busy && !_awaitingUser;
    final showIntro =
        current &&
        !trainingWait &&
        (_newRound ||
            _hasPendingPayment ||
            status != ProfessionalCloneStatus.ready);
    return NativePageBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: NativePageAppBar(
          title: '声音训练',
          textScaler: MediaQuery.textScalerOf(context),
        ),
        bottomNavigationBar: trainingWait
            ? ProfessionalTrainingWait.footer(
                () => Navigator.pop(context, ProfessionalCloneExit.voices),
              )
            : showIntro
            ? SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: NativeGradientAction(
                  actionKey: const ValueKey('chat-clone-start'),
                  label: loading
                      ? '正在处理…'
                      : _hasPendingPayment
                      ? '查询购买结果'
                      : '开始录音',
                  onPressed: _busy || _initial ? null : _begin,
                ),
              )
            : null,
        body: trainingWait
            ? ProfessionalTrainingWait(
                resultUnknown: _training?.providerResultUnknown == true,
                error: _error,
                onRestart: _busy ? null : _startAnotherRound,
                onRefresh:
                    !_busy &&
                        (_error.isNotEmpty ||
                            _training?.providerResultUnknown == true ||
                            _checks >= 18)
                    ? _load
                    : null,
              )
            : SafeArea(
                top: false,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (!current)
                      const Text('账号已变化，请返回后重新进入')
                    else if (showIntro) ...[
                      ChatCloneIntro(professional: true, onStart: _begin),
                      if (loading)
                        const Padding(
                          padding: EdgeInsets.only(top: 20),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      if (_error.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(_error, textAlign: TextAlign.center),
                      ],
                    ] else if (_settingsUnavailable) ...[
                      const Text('暂时无法确认专业音色，请重试。'),
                      TextButton(
                        onPressed: () {
                          _openedSettingsFor = null;
                          _openSettingsWhenReady();
                        },
                        child: const Text('重新检查音色'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(
                          context,
                          ProfessionalCloneExit.voices,
                        ),
                        child: const Text('返回音色页'),
                      ),
                    ] else
                      const Center(child: CircularProgressIndicator()),
                  ],
                ),
              ),
      ),
    );
  }
}
