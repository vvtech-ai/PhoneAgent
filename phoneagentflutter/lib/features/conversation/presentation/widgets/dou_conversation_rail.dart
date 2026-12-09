import '../../../calls/presentation/widgets/dou_special_frame.dart';
import '../../../../core/design/dou/dou_action_surface.dart';
import '../../../../core/design/dou/dou_avoid_region.dart';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/conversation_tokens.dart';
import 'native_conversation_close.dart';
import 'native_keyboard_mode_icon.dart';

/// Only relocates existing page actions; it never owns a task or audio lease.
class DouConversationRail extends StatelessWidget {
  const DouConversationRail({
    super.key,
    required this.onClose,
    required this.onToggle,
    required this.modelName,
    required this.onModels,
    required this.voiceMode,
    required this.speechEnabled,
    this.onToggleSpeech,
    this.voiceControl,
    this.inputEnabled = true,
    this.separateVoiceControl = false,
  });

  final String modelName;
  final VoidCallback onClose, onToggle, onModels;
  final VoidCallback? onToggleSpeech;
  final bool voiceMode, speechEnabled;
  final Widget? voiceControl;
  final bool inputEnabled;
  final bool separateVoiceControl;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: DouLayoutScope.metricsOf(context)
        .railWidth(MediaQuery.textScalerOf(context)),
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        clipBehavior: Clip.none,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                DouRailTopActions(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      NativeConversationClose(
                        onClose: onClose,
                        douSurface: true,
                      ),
                      const SizedBox(height: 12),
                      _action(
                        surface: true,
                        key: const ValueKey('conversation-speech-toggle'),
                        label: speechEnabled ? '关闭 AI 发声' : '开启 AI 发声',
                        onTap: onToggleSpeech,
                        icon: Icon(
                          speechEnabled
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 48,
                        child: _action(
                          surface: true,
                          key: const ValueKey('conversation-model'),
                          label: '通话模型：$modelName',
                          onTap: inputEnabled ? onModels : null,
                          icon: SvgPicture.asset(
                            'assets/images/conversation/model_voiceprint.svg',
                            width: 24,
                            height: 24,
                            colorFilter: inputEnabled
                                ? null
                                : const ColorFilter.mode(
                                    ConversationTokens.inactiveLabel,
                                    BlendMode.srcIn,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _inputGroup(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _inputGroup() {
    final toggle = _action(
      key: const ValueKey('toggle-text'),
      label: voiceMode ? '切换到文字输入' : '收起文字输入',
      onTap: inputEnabled ? onToggle : null,
      icon: const NativeKeyboardModeIcon(),
    );
    final control = Center(child: voiceControl ?? _voiceModeButton());
    const inset = EdgeInsets.symmetric(vertical: 8);
    if (separateVoiceControl) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DouActionSurface(padding: inset, child: toggle),
          const SizedBox(height: 4),
          control,
          const SizedBox(height: 8),
        ],
      );
    }
    // Only the glass is clipped. The microphone, pulse and hints can paint
    // outside it without enlarging the recording gesture's hit area.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(
          child: DouActionSurface(
            key: ValueKey('conversation-input-capsule'),
            child: SizedBox.expand(),
          ),
        ),
        Padding(
          padding: inset,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [toggle, const SizedBox(height: 12), control],
          ),
        ),
      ],
    );
  }

  Widget _voiceModeButton() => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: ConversationTokens.actionGradient,
    ),
    child: SizedBox.square(
      dimension: ConversationTokens.voiceButton,
      child: _action(
        key: const ValueKey('toggle-voice'),
        label: '切换到语音输入',
        onTap: inputEnabled ? onToggle : null,
        icon: const Icon(Icons.keyboard_voice_rounded, color: Colors.white),
      ),
    ),
  );

  Widget _action({
    required Key key,
    required String label,
    required VoidCallback? onTap,
    required Widget icon,
    bool surface = false,
  }) {
    final action = Semantics(
      label: label,
      button: true,
      enabled: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: IconButton(
        key: key,
        onPressed: onTap,
        icon: icon,
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
    );
    return DouAvoidRegion(
      child: surface ? DouActionSurface(child: action) : action,
    );
  }
}
