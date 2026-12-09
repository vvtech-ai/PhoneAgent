import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/design/native_app_theme.dart';
import '../core/design/native_notice.dart';
import '../features/auth/data/method_channel_legal_document_port.dart';
import '../features/auth/domain/legal_document_port.dart';
import '../features/auth/presentation/widgets/open_legal_document.dart';
import '../features/startup_privacy/presentation/startup_privacy_page.dart';

const startupPrivacyChannel = MethodChannel('phone_agent/startup_privacy');

Future<bool> hasStartupPrivacyConsent({
  MethodChannel channel = startupPrivacyChannel,
}) async {
  try {
    return await channel.invokeMethod<bool>('accepted') == true;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

class StartupPrivacyGate extends StatefulWidget {
  const StartupPrivacyGate({
    required this.startBusiness,
    this.channel = startupPrivacyChannel,
    this.documents = const MethodChannelLegalDocumentPort(),
    super.key,
  });

  final Future<Widget> Function() startBusiness;
  final MethodChannel channel;
  final LegalDocumentPort documents;

  @override
  State<StartupPrivacyGate> createState() => _StartupPrivacyGateState();
}

class _StartupPrivacyGateState extends State<StartupPrivacyGate>
    with WidgetsBindingObserver {
  bool _busy = false;
  Widget? _business;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy && _business == null) {
      _resumeIfAccepted();
    }
  }

  Future<void> _resumeIfAccepted() async {
    if (await hasStartupPrivacyConsent(channel: widget.channel) && mounted) {
      await _start();
    }
  }

  Future<void> _start({BuildContext? confirmationContext}) async {
    if (_busy || _business != null) return;
    setState(() => _busy = true);
    try {
      if (confirmationContext != null) {
        await widget.channel.invokeMethod<void>('accept');
      }
      final business = await widget.startBusiness();
      if (mounted) setState(() => _business = business);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (confirmationContext != null && confirmationContext.mounted) {
        showNativeNotice(confirmationContext, '暂时无法继续，请稍后重试');
      }
    }
  }

  Future<void> _decline(BuildContext context) async {
    if (_busy || _business != null) return;
    setState(() => _busy = true);
    try {
      await widget.channel.invokeMethod<void>('decline');
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (context.mounted) {
        showNativeNotice(context, '暂时无法退出，请稍后重试');
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      _business ??
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: NativeAppTheme.light(),
        builder: (_, child) => TooltipVisibility(visible: false, child: child!),
        home: Builder(
          builder: (context) => PopScope(
            canPop: false,
            child: StartupPrivacyPage(
              onAccept: _busy
                  ? null
                  : () => _start(confirmationContext: context),
              onDecline: _busy ? null : () => _decline(context),
              onOpenDocument: (document) =>
                  openLegalDocument(context, widget.documents, document),
            ),
          ),
        ),
      );
}
