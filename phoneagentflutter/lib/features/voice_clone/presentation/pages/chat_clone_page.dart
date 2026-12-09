import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/native_confirmation_dialog.dart';
import '../../../../core/design/native_gradient_action.dart';
import '../../../../core/design/native_card_style.dart';
import '../../../../core/design/native_notice.dart';
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/native_page_header.dart';
import '../../domain/chat_clone_session.dart';
import '../controller/chat_clone_controller.dart';
import '../widgets/chat_clone_capacity.dart';
import '../widgets/chat_clone_intro.dart';
import '../widgets/chat_clone_recording_stage.dart';
import '../widgets/chat_clone_review.dart';
import '../widgets/professional_training_wait.dart';

/// The route owns the controller and media ports; this page owns presentation.
class ChatClonePage extends StatefulWidget {
  const ChatClonePage({
    super.key,
    required this.controller,
    this.onGenerated,
    this.onPlayClip,
    this.playbackPositions,
    this.onSeekClip,
    this.onStopClip,
    this.onOpenSettings,
    this.autoStart = false,
  });
  final ChatCloneController controller;
  final bool autoStart;
  final VoidCallback? onGenerated;
  final Future<void> Function(ChatCloneClip)? onPlayClip;
  final Stream<Duration>? playbackPositions;
  final Future<void> Function(Duration)? onSeekClip;
  final Future<void> Function()? onStopClip;
  final Future<void> Function()? onOpenSettings;

  @override
  State<ChatClonePage> createState() => _ChatClonePageState();
}

class _ChatClonePageState extends State<ChatClonePage>
    with WidgetsBindingObserver {
  ChatCloneState _state = const ChatCloneState();
  late final void Function() _remove;
  bool _allowPop = false, _leaving = false, _dialogOpen = false;
  int? _pointer;
  String? _playing;
  String _playError = '';
  bool _submitting = false;
  bool get _busy => _submitting || _state.phase == ChatClonePhase.submitting;
  StreamSubscription<Duration>? _positions;
  Duration _position = Duration.zero;
  int _playGeneration = 0;

  ChatCloneController get _controller => widget.controller;
  bool get _review => {
    ChatClonePhase.review,
    ChatClonePhase.submitting,
    ChatClonePhase.succeeded,
  }.contains(_state.phase);
  bool get _professionalRetake =>
      _controller.professional && _controller.isRetaking;
  bool get _retakeSaving =>
      _professionalRetake && _state.phase == ChatClonePhase.saving;
  bool get _trainingWait =>
      _controller.professional &&
      (_busy || _state.phase == ChatClonePhase.succeeded);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _positions = widget.playbackPositions?.listen((position) {
      if (mounted &&
          _playing != null &&
          !_busy &&
          _state.phase == ChatClonePhase.review) {
        setState(() => _position = position);
      }
    }, onError: (Object _) {});
    _remove = _controller.addListener((state) {
      if (!mounted) return;
      setState(() => _state = state);
      if (state.phase == ChatClonePhase.succeeded) {
        setState(() {
          _allowPop = true;
          _submitting = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _leaving) return;
          _leaving = true;
          widget.onGenerated?.call();
          if (widget.onGenerated == null) _pop();
        });
      }
    });
    if (widget.autoStart && _state.phase == ChatClonePhase.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent != false) {
          unawaited(_controller.start());
        }
      });
    } else if (_controller.professional &&
        _state.phase == ChatClonePhase.paused &&
        _state.question != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
          unawaited(_controller.resume());
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _pointer = null;
    unawaited(_stopClip().catchError((Object _) {}));
    unawaited(_controller.pause());
  }

  Future<void> _stopClip() async {
    ++_playGeneration;
    if (mounted) {
      setState(() {
        _playing = null;
        _position = Duration.zero;
      });
    }
    await widget.onStopClip?.call();
  }

  Future<void> _play(ChatCloneClip clip) async {
    if (_busy ||
        _state.phase != ChatClonePhase.review ||
        widget.onPlayClip == null) {
      return;
    }
    final token = _playGeneration + 1;
    try {
      final wasPlaying = _playing == clip.questionId;
      await _stopClip();
      if (wasPlaying ||
          !mounted ||
          token != _playGeneration ||
          _state.phase != ChatClonePhase.review) {
        return;
      }
      setState(() {
        _playing = clip.questionId;
        _playError = '';
      });
      await widget.onPlayClip!(clip);
      if (mounted && token == _playGeneration) setState(() => _playing = null);
    } catch (_) {
      if (mounted && token == _playGeneration) {
        setState(() {
          _playing = null;
          _playError = '录音播放失败，请重试';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_busy || _state.phase != ChatClonePhase.review) return;
    dismissNativeNotice(owner: this);
    setState(() {
      _submitting = true;
      _playError = '';
    });
    String? notice;
    try {
      await _stopClip();
      if (mounted) notice = await _controller.submit();
    } catch (_) {
      if (mounted) setState(() => _playError = '无法停止回听，请稍后重试');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
    if (notice != null &&
        mounted &&
        ModalRoute.of(context)?.isCurrent != false) {
      showNativeNotice(context, notice, owner: this);
    }
  }

  Future<void> _seek(Duration position) async {
    if (_busy || _playing == null || _state.phase != ChatClonePhase.review) {
      return;
    }
    final token = _playGeneration;
    try {
      await widget.onSeekClip?.call(position);
    } catch (_) {
      if (mounted && token == _playGeneration) {
        setState(() => _playError = '播放定位失败，请重试');
      }
    }
  }

  Future<void> _retake(String questionId) async {
    if (_busy || !_controller.canRestart) return;
    try {
      await _stopClip();
      if (mounted && !_busy) await _controller.retake(questionId);
    } catch (_) {
      if (mounted) setState(() => _playError = '无法停止回听，请稍后重试');
    }
  }

  Future<void> _restart() async {
    if (_busy || !_controller.canRestart || _dialogOpen) return;
    _dialogOpen = true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => const NativeConfirmationDialog(
        title: '重新开始录音？',
        message: '将清理本次录音并从第一题重新开始。',
        confirmLabel: '重新开始',
      ),
    );
    _dialogOpen = false;
    if (accepted != true || !mounted || !_controller.canRestart) return;
    try {
      await _stopClip();
      if (mounted) await _controller.restart();
    } catch (_) {
      if (mounted) setState(() => _playError = '无法停止回听，请稍后重试');
    }
  }

  Future<void> _exit() async {
    if (_leaving || _dialogOpen || _busy || _retakeSaving) return;
    final retaking = _professionalRetake;
    if (retaking ||
        (_state.phase != ChatClonePhase.idle &&
            _state.phase != ChatClonePhase.failed &&
            (!_review || _controller.professional))) {
      _pointer = null;
      _dialogOpen = true;
      bool? accepted;
      try {
        await _controller.pause();
        if (!mounted) return;
        if (_controller.professional && _review) {
          await _stopClip().catchError((Object _) {});
          if (!mounted) return;
        }
        accepted = await showDialog<bool>(
          context: context,
          builder: (_) => retaking
              ? const NativeConfirmationDialog(
                  title: '取消本次重录？',
                  message: '返回后将保留这题原来的录音。',
                  confirmLabel: '确认返回',
                  dismissLabel: '继续重录',
                )
              : NativeConfirmationDialog(
                  title: _controller.professional ? '暂时离开？' : '结束本次录音？',
                  message: _controller.professional
                      ? '已完成的录音会保存，之后可以继续。未达到有效时长的回答需要重新录。'
                      : '当前进度不会继续。',
                  confirmLabel: _controller.professional ? '保存并退出' : '结束录音',
                  dismissLabel: '继续录音',
                ),
        );
        if (accepted == true && retaking && mounted) {
          await _controller.cancelRetake();
        }
      } finally {
        _dialogOpen = false;
      }
      if (accepted != true) {
        if (mounted && _controller.professional) await _controller.resume();
        return;
      }
      if (retaking) return;
    }
    if (!mounted) return;
    _leaving = true;
    try {
      await _stopClip();
      await _controller.close();
      if (mounted) _pop();
    } catch (_) {
      _leaving = false;
      if (mounted) setState(() => _playError = '停止录音失败，请稍后重试');
    }
  }

  void _pop() {
    dismissNativeNotice(owner: this);
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _remove();
    unawaited(_positions?.cancel());
    unawaited(
      widget.onStopClip?.call().catchError((Object _) {}) ??
          Future<void>.value(),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TooltipVisibility(
    visible: false,
    child: PopScope(
      canPop: _allowPop && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_exit());
      },
      child: NativePageBackground(
        child: Scaffold(
          backgroundColor: _controller.professional && _review && !_trainingWait
              ? Colors.white
              : Colors.transparent,
          appBar: NativePageAppBar(
            title: _controller.professional ? '声音训练' : '声音克隆',
            textScaler: MediaQuery.textScalerOf(context),
            showBack: _retakeSaving ? true : null,
            onBack: _busy || _retakeSaving ? null : _exit,
          ),
          bottomNavigationBar: _controller.professional
              ? (_trainingWait
                    ? ProfessionalTrainingWait.footer(null)
                    : _professionalFooter())
              : null,
          body: _trainingWait
              ? const ProfessionalTrainingWait()
              : Stack(
                  children: [
                    AbsorbPointer(
                      key: const ValueKey('chat-clone-busy-content'),
                      absorbing: _busy,
                      child: Builder(builder: _bodyContent),
                    ),
                    if (_busy) ...[
                      const Positioned.fill(
                        child: ModalBarrier(
                          dismissible: false,
                          color: Color(0x33000000),
                        ),
                      ),
                      Center(
                        child: Semantics(
                          liveRegion: true,
                          label: '正在提交，请稍候',
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            decoration: NativeCardStyle.decoration,
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(),
                                SizedBox(height: 16),
                                Text('正在提交，请稍候…'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    ),
  );

  Widget _bodyContent(BuildContext context) {
    final intro =
        _state.phase == ChatClonePhase.idle ||
        _state.phase == ChatClonePhase.failed;
    final notices = <Widget>[
      if (_state.overCapacity)
        ChatCloneCapacity(
          state: _state,
          liveBytes: _state.phase == ChatClonePhase.recording
              ? _state.elapsedMs * 32 + 44
              : 0,
          onRestart: _controller.canRestart ? _restart : null,
        ),
      if ((_state.error.isNotEmpty && !_professionalPromptFailed) ||
          _playError.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _playError.isNotEmpty ? _playError : _state.error,
              style: const TextStyle(color: Color(0xFFE14D46)),
            ),
          ),
        ),
      if (_state.error.contains('权限') && widget.onOpenSettings != null)
        TextButton(
          onPressed: () async {
            try {
              await widget.onOpenSettings!();
            } catch (_) {
              if (mounted) {
                setState(() => _playError = '无法打开系统设置，请稍后重试');
              }
            }
          },
          child: const Text('前往设置'),
        ),
    ];
    final display = DouLayoutScope.dataOf(context);
    final pinnedControls =
        _controller.professional &&
        display.enabled &&
        !intro &&
        !_review &&
        (display.outerDisplay ||
            display.innerDisplay &&
                MediaQuery.orientationOf(context) == Orientation.landscape);
    return SafeArea(
      top: false,
      bottom: !pinnedControls,
      child: pinnedControls
          ? _collection(pinnedControls: true, notices: notices)
          : ListView(
              key: _controller.professional && _review
                  ? const ValueKey('professional-clone-review')
                  : null,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (intro)
                  _intro()
                else if (_review)
                  _completion()
                else
                  _collection(),
                ...notices,
              ],
            ),
    );
  }

  Widget? _professionalFooter() {
    final intro =
        _state.phase == ChatClonePhase.idle ||
        _state.phase == ChatClonePhase.failed;
    if (!intro && !_review) return null;
    return ColoredBox(
      color: _review ? Colors.white : Colors.transparent,
      child: SafeArea(
        top: false,
        minimum: _review
            ? const EdgeInsets.fromLTRB(22, 12, 22, 20)
            : const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SizedBox(
          width: double.infinity,
          child: NativeGradientAction(
            actionKey: ValueKey(
              intro ? 'chat-clone-start' : 'chat-clone-submit',
            ),
            label: intro
                ? (_state.phase == ChatClonePhase.failed ? '重新开始' : '开始录音')
                : '开始训练',
            onPressed: intro
                ? () => unawaited(_controller.start())
                : _busy || _state.overCapacity
                ? null
                : () => unawaited(_submit()),
          ),
        ),
      ),
    );
  }

  Widget _intro() => ChatCloneIntro(
    retry: _state.phase == ChatClonePhase.failed,
    questionCount: _controller.professional ? 8 : _state.bank?.questions.length,
    professional: _controller.professional,
    onStart: () => unawaited(_controller.start()),
  );

  bool get _professionalPromptFailed =>
      _controller.professional &&
      _state.phase == ChatClonePhase.speaking &&
      _state.error.isNotEmpty;

  Widget _collection({
    bool pinnedControls = false,
    List<Widget> notices = const [],
  }) => ChatCloneRecordingStage(
    pinnedControls: pinnedControls,
    notices: notices,
    state: _state,
    professional: _controller.professional,
    holdControl: _hold(
      _state.phase == ChatClonePhase.ready,
      _state.phase == ChatClonePhase.recording,
      resume: _controller.professional && _state.phase == ChatClonePhase.paused,
    ),
    onEnd: () => unawaited(
      _controller.isRetaking ? _controller.cancelRetake() : _exit(),
    ),
    endLabel: _controller.isRetaking ? '取消补录' : '结束录音',
    onReplay:
        ((!_controller.professional && _state.phase == ChatClonePhase.ready) ||
            _state.phase == ChatClonePhase.speaking && _state.error.isNotEmpty)
        ? () => unawaited(_controller.replay())
        : null,
    onContinue: () => unawaited(_controller.resume()),
  );

  Widget _hold(bool ready, bool recording, {bool resume = false}) => Center(
    child: Semantics(
      label: resume ? '继续录音' : (recording ? '正在录音，松开完成' : '按住录音'),
      button: true,
      enabled: ready || recording || resume,
      onTap: resume ? () => unawaited(_controller.resume()) : null,
      child: Listener(
        onPointerDown: (event) {
          if (resume) {
            unawaited(_controller.resume());
            return;
          }
          if (!ready || _pointer != null) return;
          _pointer = event.pointer;
          unawaited(_controller.beginHold());
        },
        onPointerUp: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          unawaited(_controller.endHold());
        },
        onPointerCancel: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          unawaited(_controller.cancelHold());
        },
        child: AnimatedContainer(
          key: const ValueKey('chat-clone-hold'),
          duration: const Duration(milliseconds: 150),
          width: _controller.professional ? 76 : (recording ? 75 : 72),
          height: _controller.professional ? 76 : (recording ? 75 : 72),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: recording
                ? [const BoxShadow(color: Color(0x18EE5363), spreadRadius: 9)]
                : null,
            color: recording
                ? const Color(0xFFEE5363)
                : ready || resume
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.primary.withValues(alpha: .4),
          ),
          child: Icon(
            recording ? Icons.mic : Icons.mic_none,
            size: 36,
            color: Colors.white,
          ),
        ),
      ),
    ),
  );

  Widget _completion() => ChatCloneReview(
    state: _state,
    professional: _controller.professional,
    playingQuestionId: _playing,
    position: _position,
    onSeek: !_busy && widget.onSeekClip != null
        ? (p) => unawaited(_seek(p))
        : null,
    onRetake: !_busy && _controller.canRestart
        ? (id) => unawaited(_retake(id))
        : null,
    onRestart: !_busy && _controller.canRestart
        ? () => unawaited(_restart())
        : null,
    onSubmit:
        !_busy && _state.phase == ChatClonePhase.review && !_state.overCapacity
        ? () => unawaited(_submit())
        : null,
    onPlayClip:
        !_busy &&
            _state.phase == ChatClonePhase.review &&
            widget.onPlayClip != null
        ? (clip) => unawaited(_play(clip))
        : null,
  );
}
