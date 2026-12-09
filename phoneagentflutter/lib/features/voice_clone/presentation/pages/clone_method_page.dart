import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/business_providers.dart';
import '../../../../app/certified_recording_providers.dart';
import '../../../../app/chat_clone_providers.dart';
import '../../data/api_professional_clone.dart';

import '../../../../core/design/native_gradient_action.dart';
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../call_models/domain/call_models.dart';
import '../../../call_models/presentation/controller/call_model_controller.dart';
import '../widgets/clone_reauthentication_dialog.dart';

enum CloneMethod {
  quick,
  professional,
  professionalRedo,
  legacyQuick,
  unavailable,
}

typedef CloneMethodStart = Future<void> Function(
  BuildContext context,
  CloneMethod method,
  int? points, {
  required bool quickReauthenticationConfirmed,
});

class CloneMethodPage extends ConsumerStatefulWidget {
  const CloneMethodPage({
    super.key,
    required this.model,
    this.onStart,
    this.skipSingleMethodChooser = false,
  });
  final CallModel model;
  final CloneMethodStart? onStart;
  final bool skipSingleMethodChooser;

  @override
  ConsumerState<CloneMethodPage> createState() => _CloneMethodPageState();
}

class _CloneMethodPageState extends ConsumerState<CloneMethodPage> {
  late CloneMethod _method = widget.model.supportsQuickVoiceClone
      ? CloneMethod.quick
      : CloneMethod.professional;

  ProfessionalCloneAvailability? _availability;
  bool? _canReuse;
  bool _loading = true;
  bool _loadFailed = false, _starting = false;
  ProfessionalCloneStatus? _trainingStatus;
  bool _hasSavedAnswers = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool autoRouteWhenClosed = true}) async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    final epoch = ref.read(loginEpochProvider);
    final api = ApiProfessionalClone(ref.read(accountApiProvider));
    final recordings = ref.read(certifiedRecordingRepositoryProvider);
    try {
      final availability = await api.availability(widget.model.id);
      if (!mounted || epoch != ref.read(loginEpochProvider)) return;
      if (widget.skipSingleMethodChooser &&
          autoRouteWhenClosed &&
          ModalRoute.isCurrentOf(context) == true &&
          !availability.quickEnabled) {
        Navigator.pop(
          context,
          availability.professionalEnabled
              ? CloneMethod.professional
              : CloneMethod.unavailable,
        );
        return;
      }
      if (!availability.professionalEnabled && autoRouteWhenClosed) {
        Navigator.pop(
          context,
          availability.quickEnabled ? CloneMethod.legacyQuick : null,
        );
        return;
      }
      setState(() {
        _availability = availability;
        if (!availability.quickEnabled) {
          _method = CloneMethod.professional;
        } else if (!availability.professionalEnabled) {
          _method = CloneMethod.quick;
        }
      });
      try {
        final recording = await recordings.read();
        if (mounted && epoch == ref.read(loginEpochProvider)) {
          setState(() => _canReuse = recording.recording != null);
        }
      } catch (_) {
        // The exact server quote is read at the point of purchase.
      }
      await _loadTraining(api, epoch);
    } catch (_) {
      if (mounted && epoch == ref.read(loginEpochProvider)) {
        setState(() {
          _availability = null;
          _loadFailed = true;
          if (widget.model.supportsQuickVoiceClone) _method = CloneMethod.quick;
        });
      }
    } finally {
      if (mounted && epoch == ref.read(loginEpochProvider)) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadTraining(ApiProfessionalClone api, int? epoch) async {
    if (!mounted || epoch != ref.read(loginEpochProvider)) return;
    try {
      final training = await api.current(widget.model.id);
      if (!mounted || epoch != ref.read(loginEpochProvider)) return;
      final hasSavedAnswers =
          training != null &&
          training.status == ProfessionalCloneStatus.recording &&
          await _hasSavedAnswersFor(training);
      if (!mounted || epoch != ref.read(loginEpochProvider)) return;
      setState(() {
        _trainingStatus = training?.status;
        _hasSavedAnswers = hasSavedAnswers;
      });
    } catch (_) {
      // A failed status lookup has no authority to mark a stage complete.
    }
  }

  Future<bool> _hasSavedAnswersFor(ProfessionalCloneTraining training) async {
    try {
      final recordings = await ref.read(
        professionalCloneRecordingsProvider(training.id).future,
      );
      final draft = await restoreProfessionalCloneDraft(recordings, training);
      return draft?.clips.isNotEmpty ?? false;
    } catch (_) {
      // A local draft that cannot be restored cannot establish progress.
      return false;
    }
  }

  int? get _points {
    final availability = _availability;
    if (availability == null) return null;
    if (_method == CloneMethod.quick) return availability.quickPoints;
    final training = availability.trainingPoints;
    if (training == null) return null;
    final models = ref.read(callModelControllerProvider);
    if (_canReuse == true && _hasUsableClone(models)) {
      return training;
    }
    if (_canReuse == null) return null;
    final quick = availability.quickPoints;
    return quick == null ? null : quick + training;
  }

  bool _hasClone(CallModelState state) =>
      state.clone?.currentReady == true &&
      normalizeProvider(state.clone!.modelId) ==
          normalizeProvider(widget.model.capabilityProvider);

  bool _hasUsableClone(CallModelState state) =>
      _hasClone(state) ||
      (state.clone?.candidateReady == true &&
          normalizeProvider(state.clone!.modelId) ==
              normalizeProvider(widget.model.capabilityProvider));

  bool get _redoProfessional =>
      _trainingStatus == ProfessionalCloneStatus.ready;

  Future<void> _start() async {
    if (_starting) return;
    final method = _loadFailed || _availability?.professionalEnabled == false
        ? CloneMethod.legacyQuick
        : _method == CloneMethod.professional && _redoProfessional
        ? CloneMethod.professionalRedo
        : _method;
    final onStart = widget.onStart;
    if (onStart == null) {
      Navigator.pop(context, method);
      return;
    }
    final owner = ref.read(loginEpochProvider);
    setState(() => _starting = true);
    try {
      final points = _points;
      final redoQuick =
          method == CloneMethod.quick &&
          points != null &&
          _hasClone(ref.read(callModelControllerProvider));
      if (method == CloneMethod.quick &&
          points != null &&
          (redoQuick || points > 0)) {
        final confirmed = await confirmQuickClonePayment(
          context,
          points: points,
          redo: redoQuick,
        );
        if (!confirmed || !mounted || owner != ref.read(loginEpochProvider)) {
          return;
        }
      }
      if (mounted && owner == ref.read(loginEpochProvider)) {
        await onStart(
          context,
          method,
          points,
          quickReauthenticationConfirmed: redoQuick,
        );
        if (mounted &&
            owner == ref.read(loginEpochProvider) &&
            ModalRoute.of(context)?.isCurrent == true) {
          if (method == CloneMethod.quick) {
            await _load(autoRouteWhenClosed: false);
          } else if (method == CloneMethod.professional ||
              method == CloneMethod.professionalRedo) {
            await _load(autoRouteWhenClosed: false);
          }
        }
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(accountApiProvider);
    ref.watch(certifiedRecordingRepositoryProvider);
    final points = _points;
    final modelState = ref.watch(callModelControllerProvider);
    final quickReady =
        _hasClone(modelState) &&
        _trainingStatus != ProfessionalCloneStatus.ready;
    final redo = _method == CloneMethod.quick
        ? _hasClone(modelState) && _availability?.professionalEnabled == true
        : _redoProfessional;
    final action = redo
        ? (_method == CloneMethod.quick ? '重新克隆声音' : '重新进行专业训练')
        : '开始声音克隆';
    final canContinue =
        !_loading &&
        (!redo || points != null) &&
        (_method == CloneMethod.quick
            ? (_availability?.quickEnabled ??
                  widget.model.supportsQuickVoiceClone)
            : _availability?.professionalEnabled == true);
    final (professionalFooter, professionalDetail) = switch (_trainingStatus) {
      ProfessionalCloneStatus.recording when _hasSavedAnswers => ('录制中', null),
      ProfessionalCloneStatus.training => ('训练中', null),
      ProfessionalCloneStatus.failed => ('训练未完成', null),
      ProfessionalCloneStatus.ready => ('已完成', null),
      _ => ('录音 8 题', '训练约 5 分钟'),
    };
    return NativePageBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: NativePageAppBar(
          title: '声音克隆',
          textScaler: MediaQuery.textScalerOf(context),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                  children: [
                    Align(
                      child: CircleAvatar(
                        radius: 24,
                        backgroundColor: const Color(0xFFE8F3FF),
                        child: Icon(
                          Icons.mic_none,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '选择声音克隆方式',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '让 AI 用你的声音说话，听起来更自然、更像你。',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: Color(0xFF667085)),
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final stacked =
                            constraints.maxWidth < 245 ||
                            MediaQuery.textScalerOf(context).scale(16) > 24;
                        final quick = _choice(
                          CloneMethod.quick,
                          '快速克隆',
                          '基础还原',
                          '呈现基本音色\n满足日常通话',
                          quickReady ? '已完成' : '立即完成',
                          alignFooter: !stacked,
                          enabled:
                              _availability?.quickEnabled ??
                              widget.model.supportsQuickVoiceClone,
                        );
                        final professional = _choice(
                          CloneMethod.professional,
                          '专业训练',
                          '精细还原',
                          '更贴近说话习惯\n语气、停顿更自然',
                          professionalFooter,
                          alignFooter: !stacked,
                          detail: professionalDetail,
                          enabled: _availability?.professionalEnabled == true,
                        );
                        if (stacked) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              quick,
                              const SizedBox(height: 12),
                              professional,
                            ],
                          );
                        }
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: quick),
                              const SizedBox(width: 10),
                              Expanded(child: professional),
                            ],
                          ),
                        );
                      },
                    ),
                    if (_loadFailed)
                      ListTile(
                        title: const Text('专业训练配置暂时无法读取'),
                        trailing: TextButton(
                          onPressed: _starting ? null : _load,
                          child: const Text('重试'),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: NativeGradientAction(
                    label: points == null ? action : '$action · $points 积分',
                    onPressed: canContinue && !_starting ? _start : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choice(
    CloneMethod value,
    String title,
    String grade,
    String description,
    String status, {
    String? detail,
    required bool enabled,
    required bool alignFooter,
  }) {
    final selected = _method == value;
    final primary = Theme.of(context).colorScheme.primary;
    final onTap = enabled && !_loading && !_starting
        ? () => setState(() => _method = value)
        : null;
    final decoration = BoxDecoration(
      color: selected ? const Color(0xFFEDF6FF) : const Color(0xCCFFFFFF),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: selected ? primary : const Color(0xFFE4EAF0),
        width: selected ? 2 : 1,
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x08101114),
          offset: Offset(0, 4),
          blurRadius: 10,
        ),
      ],
    );
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onTap != null,
      child: InkWell(
        key: ValueKey('clone-method-${value.name}'),
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Ink(
          decoration: decoration,
          // Ink includes the border in its insets.
          padding: selected
              ? const EdgeInsets.symmetric(horizontal: 13, vertical: 17)
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  height: 25 / 18,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? primary
                      : enabled
                      ? const Color(0xFF111827)
                      : const Color(0xFF8993A2),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                grade,
                style: const TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  color: Color(0xFF526176),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.9,
                  color: Color(0xFF607087),
                ),
              ),
              const SizedBox(height: 16),
              if (alignFooter) const Spacer(),
              Container(
                key: ValueKey('clone-method-footer-${value.name}'),
                constraints: const BoxConstraints(minHeight: 62),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0xFFDCE6F1))),
                ),
                padding: const EdgeInsets.only(top: 12),
                alignment: Alignment.centerLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.6,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF187AC5),
                      ),
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 5),
                      Text(
                        detail,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 17 / 12,
                          color: Color(0xFF187AC5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
