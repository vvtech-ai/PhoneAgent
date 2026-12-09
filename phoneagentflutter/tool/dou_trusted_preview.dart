import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phone_agent/app/dou_layout_host.dart';
import 'package:phone_agent/core/design/auth_tokens.dart';
import 'package:phone_agent/core/platform/dou_layout_port.dart';
import 'package:phone_agent/features/trusted_caller/domain/trusted_caller.dart';
import 'package:phone_agent/features/trusted_caller/domain/trusted_incoming_identity.dart';
import 'package:phone_agent/features/trusted_caller/presentation/pages/trusted_caller_introduction_page.dart';
import 'package:phone_agent/features/trusted_caller/presentation/pages/trusted_identity_credentials_page.dart';

Future<void> main() async {
  if (!kDebugMode) throw UnsupportedError('Trusted preview is debug-only');
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.ensureSemantics();
  final initial = await initializeDouOrientation();
  runApp(DouTrustedPreviewApp(initialSnapshot: initial));
}

/// Formal self-drawn pages, real native geometry, no trusted-caller SDK or IO.
class DouTrustedPreviewApp extends StatefulWidget {
  const DouTrustedPreviewApp({super.key, this.initialSnapshot});
  final DouPlatformSnapshot? initialSnapshot;
  @override
  State<DouTrustedPreviewApp> createState() => _PreviewState();
}

class _PreviewState extends State<DouTrustedPreviewApp> {
  int started = 0, exited = 0;
  static const identity = TrustedIncomingIdentity(
    owner: TrustedCallerOwner('synthetic-preview', 'synthetic-phone', 1),
    eventId: 'synthetic-identity-preview',
    verification: TrustedIdentityVerification.verified,
    name: '合成来电（MOCK）',
    title: '仅用于界面与分区验收',
    department: '合成部门',
    position: '合成职位',
    company: '无真实来电或认证',
    caller: '12025550100',
    target: 'synthetic-phone',
    serial: 'synthetic-serial',
    sequence: 'synthetic-sequence',
    issuer: '合成颁发机构（MOCK）',
    callTime: '合成时间',
    issuedAt: '合成日期',
  );

  void _close(BuildContext page, {bool start = false}) {
    if (!mounted || !page.mounted || ModalRoute.of(page)?.isCurrent != true) {
      return;
    }
    setState(() {
      if (start) {
        started++;
      } else {
        exited++;
      }
    });
    Navigator.of(page).pop();
  }

  Future<void> _open(BuildContext context, {required bool introduction}) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (page) => introduction
              ? TrustedCallerIntroductionPage(
                  onStart: () => _close(page, start: true),
                  onExit: () => _close(page),
                )
              : TrustedIdentityCredentialsPage(
                  identity: identity,
                  onBack: () => _close(page),
                ),
        ),
      );

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AuthTokens.accent,
      ).copyWith(primary: AuthTokens.accent),
    ),
    builder: (context, child) => DouLayoutHost(
      initialSnapshot: widget.initialSnapshot,
      child: TooltipVisibility(visible: false, child: child!),
    ),
    home: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('MOCK · 可信页面验收')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text('未接入SDK，不认证、不接听、不上传；凭证为合成数据。'),
              Text('开始回调 $started 次 · 退出回调 $exited 次'),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => _open(context, introduction: true),
                child: const Text('可信来电介绍（合成）'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _open(context, introduction: false),
                child: const Text('可信身份凭证（合成）'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
