import 'dou_special_frame.dart';
import '../../../../core/design/dou/dou_modal_region.dart';
import '../../../../core/design/dou/dou_avoid_region.dart';
import '../../../../core/design/dou/dou_action_surface.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';

import 'package:flutter/material.dart';

import '../../../../core/design/ai_content_notice.dart';
import '../controller/call_presentation.dart';
import '../controller/call_session_state.dart';
import 'call_icons.dart';
import 'native_call_audio_source_sheet.dart';

const _labelGap = 8.0;
const _labelStyle = TextStyle(
  color: Colors.white,
  fontSize: 12,
  fontWeight: FontWeight.bold,
);

class CallControls extends StatelessWidget {
  const CallControls({
    super.key,
    required this.call,
    required this.monitor,
    required this.onMonitor,
    required this.onHangup,
    required this.onSource,
    this.vertical = false,
    this.includeAiNotice = true,
  });
  final bool vertical, includeAiNotice;
  final CallSessionState call;
  final CallMonitorView monitor;
  final VoidCallback onMonitor, onHangup, onSource;
  @override
  Widget build(BuildContext context) {
    final dou = DouLayoutScope.dataOf(context).enabled;
    final grouped = dou && vertical;
    final monitorButton = _button(
      '监听',
      monitor.playing ? '停止监听' : '开始监听',
      CallIcons.icon(CallIcons.listen, off: monitor.playing),
      CallPresentation.active(call) && !monitor.busy ? onMonitor : null,
      grouped: grouped,
    );
    final sourceButton = _button(
      monitor.source.label,
      '音源，${monitor.source.label}',
      CallIcons.icon(CallIcons.source(monitor.source)),
      CallPresentation.active(call) && !monitor.controlsBusy ? onSource : null,
      grouped: grouped,
    );
    final hangup = _button(
      call.hangingUp ? '挂断中' : '挂断',
      '挂断',
      CallIcons.icon(CallIcons.hangup),
      call.canHangUp ? onHangup : null,
      danger: true,
    );
    final actions = Flex(
      direction: vertical ? Axis.vertical : Axis.horizontal,
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (grouped) ...[
          DouActionGroup(
            axis: Axis.vertical,
            dark: true,
            children: [monitorButton, sourceButton],
          ),
          const SizedBox(height: 20),
          hangup,
        ] else ...[
          monitorButton,
          if (vertical) const SizedBox(height: 24),
          hangup,
          if (vertical) const SizedBox(height: 24),
          sourceButton,
        ],
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dou && !vertical)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 312),
            child: actions,
          )
        else if (grouped)
          DouRailTopActions(child: actions)
        else
          actions,
        if (includeAiNotice)
          SizedBox(
            height: _labelGap + AiContentNotice.iosSafeAreaAdjustment(context),
          ),
        if (includeAiNotice) const AiContentNotice.dark(),
      ],
    );
  }

  Widget _button(
    String label,
    String semantic,
    Widget icon,
    VoidCallback? onTap, {
    bool danger = false,
    bool grouped = false,
  }) => DouAvoidRegion(
    child: Opacity(
      opacity: onTap == null ? .38 : 1,
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: semantic,
              button: true,
              enabled: onTap != null,
              onTap: onTap,
              child: ExcludeSemantics(
                child: Material(
                  color: danger
                      ? const Color(0xFFEF4444)
                      : grouped
                      ? Colors.transparent
                      : const Color(0xFF252A34),
                  shape: const CircleBorder(),
                  child: InkWell(
                    key: ValueKey('call-$semantic'),
                    onTap: onTap,
                    customBorder: const CircleBorder(),
                    child: SizedBox.square(
                      dimension: 52,
                      child: Center(child: icon),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: _labelGap),
            Text(
              label,
              maxLines: vertical ? null : 1,
              textAlign: vertical ? TextAlign.center : null,
              style: _labelStyle,
            ),
          ],
        ),
      ),
    ),
  );
}

Future<CallAudioSource?> showCallAudioSources(
  BuildContext context,
  CallMonitorView monitor, {
  bool preview = false,
}) => showDouModalBottomSheet<CallAudioSource>(
  context: context,
  isScrollControlled: true,
  backgroundColor: const Color(0xFF191D25),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  barrierColor: const Color(0x99000000),
  enableDrag: false,
  builder: (context) => NativeCallAudioSourceSheet(
    monitor: monitor,
    preview: preview,
    onSelect: (source) => Navigator.pop(context, source),
    onCancel: () => Navigator.pop(context),
  ),
);
