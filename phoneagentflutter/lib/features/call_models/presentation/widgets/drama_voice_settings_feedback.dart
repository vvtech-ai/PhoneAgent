import 'package:flutter/material.dart';

import '../../../../core/design/native_notice.dart';
import '../controller/drama_voice_settings_controller.dart';

/// Transient operation feedback uses the shared Toast, owned by this page.
/// Persistent recovery state and confirmation remain in the page itself.
class DramaVoiceSettingsFeedback extends StatefulWidget {
  const DramaVoiceSettingsFeedback({
    super.key,
    required this.controller,
    required this.child,
  });
  final DramaVoiceSettingsController controller;
  final Widget child;
  @override
  State<DramaVoiceSettingsFeedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<DramaVoiceSettingsFeedback> {
  String _error = '';
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(DramaVoiceSettingsFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      dismissNativeNotice(owner: oldWidget.controller);
      _error = '';
      widget.controller.addListener(_changed);
    }
  }

  void _changed() {
    final message = widget.controller.error;
    if (_error == message) return;
    _error = message;
    if (message.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.controller.error == message &&
          ModalRoute.of(context)?.isCurrent != false) {
        showNativeNotice(context, message, owner: widget.controller);
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    dismissNativeNotice(owner: widget.controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
