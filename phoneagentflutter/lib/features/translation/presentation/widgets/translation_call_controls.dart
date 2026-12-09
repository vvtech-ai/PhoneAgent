import '../../../calls/presentation/widgets/dou_special_frame.dart';
import '../../../../core/design/dou/dou_avoid_region.dart';
import '../../../../core/design/dou/dou_action_surface.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';

import 'package:flutter/material.dart';

import '../../../../core/design/ai_content_notice.dart';

import '../../domain/translation_call_view.dart';
import 'translation_dtmf_pad.dart';
import 'translation_entered_digits.dart';

const _labelStyle = TextStyle(color: Color(0xFFDCE3F0), fontSize: 13);
const _labelGap = 7.0;

class TranslationCallControls extends StatelessWidget {
  const TranslationCallControls({
    super.key,
    required this.state,
    required this.onMute,
    required this.onSpeaker,
    required this.onPad,
    required this.onDigit,
    required this.onHangup,
    this.includeAiNotice = true,
    this.vertical = false,
    this.wideDialPad = false,
  });
  final bool includeAiNotice, vertical;
  final bool wideDialPad;
  final TranslationCallView state;

  TranslationCallControls get actionsOnly => _withoutNotice(vertical: vertical);
  TranslationCallControls get railActions => _withoutNotice(vertical: true);
  TranslationCallControls get expandedPadActions => _withoutNotice(wide: true);

  TranslationCallControls _withoutNotice({
    bool wide = false,
    bool vertical = false,
  }) => TranslationCallControls(
    key: key,
    state: state,
    onMute: onMute,
    onSpeaker: onSpeaker,
    onPad: onPad,
    onDigit: onDigit,
    onHangup: onHangup,
    includeAiNotice: false,
    vertical: vertical,
    wideDialPad: wide,
  );
  final VoidCallback onMute, onSpeaker, onPad, onHangup;
  final ValueChanged<String> onDigit;
  @override
  Widget build(BuildContext context) {
    final grouped = DouLayoutScope.dataOf(context).enabled;
    final related = <Widget>[
      _Control(
        '静音',
        state.muted ? Icons.mic_off : Icons.mic,
        state.muted,
        state.terminal || state.stopping || state.controlsBusy ? null : onMute,
        grouped: grouped,
      ),
      if (vertical && !grouped) const SizedBox(height: 20),
      _Control(
        '拨号盘',
        Icons.dialpad,
        state.dialPad,
        state.terminal || state.stopping || state.controlsBusy ? null : onPad,
        grouped: grouped,
      ),
      if (vertical && !grouped) const SizedBox(height: 20),
      _Control(
        '扬声器',
        state.speaker ? Icons.volume_up : Icons.volume_off,
        state.speaker,
        state.terminal || state.stopping || state.controlsBusy
            ? null
            : onSpeaker,
        grouped: grouped,
      ),
    ];
    final hangup = _Control(
      '挂断',
      Icons.call_end,
      true,
      state.terminal || state.stopping ? null : onHangup,
      danger: true,
    );
    if (vertical && grouped) {
      return CustomMultiChildLayout(
        delegate: _TranslationRailLayout(),
        children: [
          LayoutId(
            id: _RailSlot.actions,
            child: SingleChildScrollView(
              primary: false,
              child: DouRailTopActions(
                child: DouActionGroup(
                  axis: Axis.vertical,
                  dark: true,
                  children: related,
                ),
              ),
            ),
          ),
          LayoutId(
            id: _RailSlot.hangup,
            child: SingleChildScrollView(primary: false, child: hangup),
          ),
        ],
      );
    }
    final pad = state.dialPad
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!grouped && !wideDialPad)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: TranslationEnteredDigits(value: state.dtmf),
                ),
              TranslationDtmfPad(
                expanded: wideDialPad,
                enabled:
                    !state.terminal && !state.stopping && !state.controlsBusy,
                onDigit: onDigit,
                enhanced:
                    state.dtmfFeedbackAvailable &&
                    state.enhancedDtmfFeedback &&
                    Theme.of(context).platform == TargetPlatform.android,
              ),
              const SizedBox(height: 12),
            ],
          )
        : const SizedBox(width: double.infinity);
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        Theme.of(context).platform == TargetPlatform.iOS;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!vertical && animate)
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: pad,
          )
        else if (!vertical)
          pad,
        if (grouped)
          DouActionGroup(
            axis: vertical ? Axis.vertical : Axis.horizontal,
            dark: true,
            children: related,
          )
        else
          Padding(
            padding: EdgeInsets.symmetric(horizontal: wideDialPad ? 2 : 0),
            child: Flex(
              direction: vertical ? Axis.vertical : Axis.horizontal,
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
              children: related,
            ),
          ),
        const SizedBox(height: 14),
        hangup,
        if (includeAiNotice) ...[
          SizedBox(
            height: _labelGap + AiContentNotice.iosSafeAreaAdjustment(context),
          ),
          const AiContentNotice.dark(),
        ],
      ],
    );
  }
}

enum _RailSlot { actions, hangup }

class _TranslationRailLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final hangup = layoutChild(
      _RailSlot.hangup,
      BoxConstraints.tightFor(width: size.width)
          .copyWith(maxHeight: size.height),
    );
    final bottom = (size.height - hangup.height).clamp(0.0, size.height);
    layoutChild(
      _RailSlot.actions,
      BoxConstraints.tightFor(width: size.width)
          .copyWith(maxHeight: (bottom - 14).clamp(0.0, bottom)),
    );
    positionChild(_RailSlot.actions, Offset.zero);
    positionChild(_RailSlot.hangup, Offset(0, bottom));
  }

  @override
  bool shouldRelayout(_TranslationRailLayout oldDelegate) => false;
}

/// v65 TranslationCallScreen uses these platform vector icons and 64dp controls.
class _Control extends StatelessWidget {
  const _Control(
    this.label,
    this.icon,
    this.active,
    this.onTap, {
    this.danger = false,
    this.grouped = false,
  });
  final String label;
  final IconData icon;
  final bool active, danger, grouped;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => DouAvoidRegion(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          key: ValueKey('translation-control-$label'),
          toggled: danger ? null : active,
          button: true,
          enabled: onTap != null,
          label: label,
          onTap: onTap,
          child: ExcludeSemantics(
            child: SizedBox.square(
              dimension: 64,
              child: Material(
                color: danger
                    ? const Color(0xFFFF3B35)
                    : active
                    ? const Color(0xFF506489)
                    : grouped
                    ? Colors.transparent
                    : const Color(0xFF31476F),
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: onTap,
                  customBorder: const CircleBorder(),
                  child: Icon(icon, color: Colors.white, size: 28),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: _labelGap),
        ExcludeSemantics(child: Text(label, style: _labelStyle)),
      ],
    ),
  );
}
