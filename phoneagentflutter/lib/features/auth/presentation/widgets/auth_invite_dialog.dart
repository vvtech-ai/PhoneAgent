import 'package:flutter/material.dart';

import '../../../../core/design/native_business_dialog.dart';
import '../../../../core/design/native_notice.dart';
import '../../../invite/domain/invite.dart';
import '../../domain/auth_gateway.dart';
import 'auth_widgets.dart';

class AuthInviteDialog extends StatefulWidget {
  const AuthInviteDialog({
    super.key,
    required this.initialCode,
    required this.onConfirm,
    this.allowEmpty = false,
  });

  final String initialCode;
  final Future<void> Function(String) onConfirm;
  final bool allowEmpty;

  @override
  State<AuthInviteDialog> createState() => _AuthInviteDialogState();
}

class _AuthInviteDialogState extends State<AuthInviteDialog> {
  late final TextEditingController _code;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _code = TextEditingController(text: widget.initialCode);
  }

  @override
  void dispose() {
    dismissNativeNotice(owner: this);
    _code.dispose();
    super.dispose();
  }

  Future<void> _apply(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    FocusScope.of(context).unfocus();
    try {
      await action();
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final message = switch (error) {
        InviteFailure e => e.message,
        AuthMessageFailure e => e.message,
        AuthFailure.invalidInvite => '邀请码无效或已失效，请检查后重试',
        _ => '暂时无法验证邀请码，请稍后重试',
      };
      showNativeNotice(context, message, centered: true, owner: this);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => NativeBusinessDialog(
    title: '填写邀请码',
    confirmLabel: _busy ? '验证中…' : '确认',
    allowBack: !_busy,
    onDismiss: _busy ? null : () => Navigator.of(context).pop(),
    onConfirm: _busy || (!widget.allowEmpty && _code.text.trim().isEmpty)
        ? null
        : () => _apply(() => widget.onConfirm(_code.text.trim())),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AuthInputGroup(
          child: TextField(
            key: const ValueKey('optionalInviteInput'),
            controller: _code,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              hintText: '请输入邀请码',
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 14),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ],
    ),
  );
}
