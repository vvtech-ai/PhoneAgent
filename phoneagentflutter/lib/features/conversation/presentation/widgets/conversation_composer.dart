import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/dou/dou_avoid_region.dart';
import 'dou_conversation_text_dock_layout.dart';
import '../../../../core/design/ai_content_notice.dart';
import '../../../../core/design/conversation_tokens.dart';
import '../../../../core/design/frosted_scroll_frame.dart';
import 'voice_composer_binding.dart';
import 'native_keyboard_mode_icon.dart';
import 'voice_hold_button.dart';
import 'native_conversation_model_selector.dart';
import 'conversation_text_dock.dart';
import 'conversation_ai_content_notice.dart';
import 'native_task_submit_button.dart';
import 'speech_stop_hold_control.dart';
import '../controller/task_draft_controller.dart';
import '../../domain/drafts/task_draft.dart';

/// Keeps the editor/gesture owner mounted while a page places its controls.
typedef ConversationComposerLayoutBuilder = Widget Function(
  BuildContext context,
  Widget composer,
  Widget voiceControl,
  bool canChangeContext,
  bool taskStopControl,
);

class ConversationComposer extends StatefulWidget {
  const ConversationComposer({
    super.key,
    this.compact = false,
    required this.voiceMode,
    required this.canSend,
    required this.modelName,
    required this.onToggle,
    required this.onSend,
    required this.onNotice,
    required this.onModels,
    this.onAttachments,
    this.voice,
    this.draft,
    this.onStop,
    this.stopping = false,
    this.inputBlocked = false,
    this.auxiliaryEnabled = true,
    this.layoutBuilder,
  });
  final bool voiceMode, canSend;
  final bool compact;
  final String modelName;
  final VoidCallback onToggle, onModels;
  final VoidCallback? onAttachments;
  final bool Function(String) onSend;
  final ValueChanged<String> onNotice;
  final VoiceComposerBinding? voice;
  final TaskDraftController? draft;
  final VoidCallback? onStop;
  final bool stopping;
  final bool inputBlocked;
  final bool auxiliaryEnabled;
  final ConversationComposerLayoutBuilder? layoutBuilder;
  @override
  State<ConversationComposer> createState() => _ComposerState();
}

class _ComposerState extends State<ConversationComposer> {
  final _input = TextEditingController();
  final _voiceControlKey = GlobalKey();
  bool _speechHold = false;
  bool get _canChangeContext =>
      widget.auxiliaryEnabled &&
      widget.canSend &&
      !widget.inputBlocked &&
      !widget.stopping &&
      widget.onStop == null &&
      !_speechHold &&
      (widget.voice?.state.canPress ?? true);

  VoidCallback? get _attachments => _canChangeContext
      ? widget.onAttachments ?? () => widget.onNotice('此演练未接附件端口')
      : null;
  @override
  void initState() {
    super.initState();
    widget.draft?.addListener(_restoreDraft);
    _restoreDraft();
  }

  @override
  void didUpdateWidget(ConversationComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.draft != widget.draft) {
      oldWidget.draft?.removeListener(_restoreDraft);
      widget.draft?.addListener(_restoreDraft);
      _restoreDraft();
    }
  }

  void _restoreDraft() {
    final draft = widget.draft;
    if (draft == null || !mounted) return;
    final value = draft.value;
    _input.value = TextEditingValue(
      text: value.text,
      selection: TextSelection(
        baseOffset: value.start.clamp(0, value.text.length),
        extentOffset: value.end.clamp(0, value.text.length),
      ),
    );
    setState(() {});
  }

  @override
  void dispose() {
    widget.draft?.removeListener(_restoreDraft);
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final accepted =
        widget.canSend &&
        (widget.draft?.submit(widget.onSend) ?? widget.onSend(_input.text));
    if (accepted) {
      _input.clear();
      FocusScope.of(context).unfocus();
      setState(() {});
    }
  }

  Widget _sideButton({
    Key? key,
    required String label,
    required VoidCallback? onTap,
    required Widget icon,
  }) => SizedBox(
    width: 48,
    height: 48,
    child: Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: IconButton(
        key: key,
        padding: EdgeInsets.zero,
        onPressed: onTap,
        icon: icon,
      ),
    ),
  );

  void _toggle() {
    FocusScope.of(context).unfocus();
    widget.onToggle();
  }

  bool get _interruptsSpeech =>
      !widget.stopping &&
      (widget.voice?.canInterruptReply == true || _speechHold);

  bool get _showsTaskStop =>
      !_interruptsSpeech && (widget.onStop != null || widget.stopping);

  Widget _voiceControl(bool inRail) => KeyedSubtree(
    key: _voiceControlKey,
    child: _interruptsSpeech
        ? SpeechStopHoldControl(
            binding: widget.voice,
            canStart:
                !widget.inputBlocked &&
                widget.canSend &&
                widget.onStop == null &&
                !widget.stopping,
            onHoldChanged: (value) {
              if (mounted) setState(() => _speechHold = value);
            },
            onStop: widget.onStop,
          )
        : _showsTaskStop
        ? NativeTaskSubmitButton(
            voiceControl: true,
            canSend: false,
            onSend: () {},
            onStop: widget.onStop,
            stopping: widget.stopping,
          )
        : VoiceHoldButton(
            binding: widget.voice,
            enabled: !widget.inputBlocked && widget.canSend,
            hintToLeading: inRail,
            icon: const Icon(
              Icons.keyboard_voice_rounded,
              size: 25,
              color: Colors.white,
            ),
            onUnavailable: () => widget.onNotice('此演练未接语音端口，请切换文字输入'),
          ),
  );

  Widget _controls(Widget voiceControl) => widget.voiceMode
      ? SizedBox(
          width: double.infinity,
          height: ConversationTokens.controlSlot,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: DouLayoutScope.metricsOf(context).sideRail
                ? Alignment.centerRight
                : Alignment.center,
            children: [
              Positioned(
                left: 14,
                child: _sideButton(
                  label: '添加图片',
                  onTap: _attachments,
                  icon: Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: _canChangeContext
                        ? ConversationTokens.ink
                        : ConversationTokens.inactiveLabel,
                  ),
                ),
              ),
              voiceControl,
              if (!DouLayoutScope.metricsOf(context).sideRail)
                Positioned(
                  right: 16,
                  child: _sideButton(
                    key: const ValueKey('toggle-text'),
                    label: '切换到文字输入',
                    onTap: _toggle,
                    icon: const NativeKeyboardModeIcon(),
                  ),
                ),
            ],
          ),
        )
      : ConversationTextDock(
          compact: widget.compact,
          showModeControl: !DouLayoutScope.metricsOf(context).sideRail,
          controller: _input,
          enabled: widget.canSend,
          onChanged: (_) {
            widget.draft?.edit(
              TaskDraft(
                _input.text,
                start: _input.selection.baseOffset,
                end: _input.selection.extentOffset,
              ),
            );
            setState(() {});
          },
          onSend: _send,
          onStop: !widget.stopping && widget.voice?.canInterruptReply == true
              ? widget.voice?.onStopSpeech ?? widget.onStop
              : widget.onStop,
          stopping: widget.stopping,
          onAttachments: _attachments,
          onVoice: _toggle,
        );

  @override
  Widget build(BuildContext context) {
    final inRail =
        DouLayoutScope.metricsOf(context).sideRail &&
        widget.layoutBuilder != null;
    final voiceControl = _voiceControl(inRail);
    final composer = Builder(
      builder: (context) => _composer(context, voiceControl, inRail),
    );
    return widget.layoutBuilder?.call(
          context,
          composer,
          voiceControl,
          _canChangeContext,
          _showsTaskStop,
        ) ??
        composer;
  }

  Widget _composer(BuildContext context, Widget voiceControl, bool inRail) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final noticeAdjustment = AiContentNotice.iosSafeAreaAdjustment(context);
    // Scaffold removes consumed viewInsets from its body after resizing. Read
    // the owning view only to detect the keyboard, never to add its height again.
    final keyboardVisible =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        View.of(context).viewInsets.bottom > 0;
    final dou = DouLayoutScope.metricsOf(context);
    final useBottomMask =
        dou.enabled &&
        !dou.sideRail &&
        DouLayoutScope.dataOf(context).innerDisplay &&
        MediaQuery.orientationOf(context) == Orientation.portrait;
    const maskFade = 12.0;
    final contents = AnimatedPadding(
      duration: reduceMotion
          ? Duration.zero
          : ConversationTokens.motionDuration,
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        keyboardVisible
            ? AiContentNotice.keyboardSpacing
            : AiContentNotice.bottomSpacing - noticeAdjustment,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!inRail)
            SizedBox(
              height: dou.sideRail && widget.voiceMode
                  ? (MediaQuery.textScalerOf(context).scale(16) + 12).clamp(
                          48.0,
                          double.infinity,
                        ) +
                        64 +
                        MediaQuery.textScalerOf(context).scale(16)
                  : null,
              child: AnimatedAlign(
                duration: reduceMotion
                    ? Duration.zero
                    : ConversationTokens.motionDuration,
                heightFactor: 1,
                alignment: dou.sideRail && widget.voiceMode
                    ? (widget.voice?.guideHint.isNotEmpty == true
                          ? Alignment.topRight
                          : Alignment.bottomRight)
                    : Alignment.bottomLeft,
                child: NativeConversationModelSelector(
                  key: const ValueKey('conversation-model'),
                  name: widget.modelName,
                  onPressed: _canChangeContext ? widget.onModels : null,
                ),
              ),
            ),
          if (!inRail || !widget.voiceMode) ...[
            const SizedBox(height: 8),
            DouAvoidRegion(child: _controls(voiceControl)),
          ],
          SizedBox(height: 8 + noticeAdjustment),
          const ConversationAiContentNotice(),
        ],
      ),
    );
    final composer = !dou.enabled
        ? contents
        : DouConversationTextDockLayout(
            wide: dou.wide && !widget.voiceMode,
            canMove: _canChangeContext,
            child: DecoratedBox(
              key: const ValueKey('dou-composer-backdrop'),
              decoration: BoxDecoration(
                // The DOU input floats above the timeline. Fade messages under
                // its surface without shrinking the scroll viewport.
                gradient: widget.voiceMode || useBottomMask
                    ? null
                    : const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, .25],
                        colors: [
                          Color(0x00F3F6FB),
                          ConversationTokens.textSurface,
                        ],
                      ),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  if (useBottomMask)
                    const Positioned.fill(
                      child: AbsorbPointer(
                        child: FrostedScrollSurface(
                          tint: Color(0x00EAF0F6),
                          fadeExtent: maskFade,
                        ),
                      ),
                    ),
                  contents,
                ],
              ),
            ),
          );
    return composer;
  }
}
