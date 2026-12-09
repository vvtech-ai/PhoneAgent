import 'package:flutter/material.dart';

import '../../auth/domain/legal_document_port.dart';

const _ink = Color(0xFF15171A);
const _providerBackground = Color(0xFFF7F7F8);
const _informationBackground = Color(0xFFF5FAF6);
const _imagePath = 'assets/images/startup_privacy';

class StartupPrivacyPage extends StatelessWidget {
  const StartupPrivacyPage({
    required this.onAccept,
    required this.onDecline,
    required this.onOpenDocument,
    super.key,
  });

  final VoidCallback? onAccept, onDecline;
  final ValueChanged<LegalDocument> onOpenDocument;

  @override
  Widget build(BuildContext context) {
    final pageWidth =
        MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal;
    final compact = pageWidth <= 350;
    return Scaffold(
      backgroundColor: pageWidth > 430 ? const Color(0xFFF5F5F6) : Colors.white,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(
                    letterSpacing: 0,
                    fontWeight: FontWeight.w400,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 38),
                          child: _PrivacyDisclosure(
                            compact: compact,
                            onOpenDocument: onOpenDocument,
                          ),
                        ),
                      ),
                      SafeArea(
                        top: false,
                        minimum: const EdgeInsets.only(bottom: 24),
                        child: _ConsentActions(
                          onAccept: onAccept,
                          onDecline: onDecline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrivacyDisclosure extends StatelessWidget {
  const _PrivacyDisclosure({
    required this.compact,
    required this.onOpenDocument,
  });

  final bool compact;
  final ValueChanged<LegalDocument> onOpenDocument;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Image.asset(
          '$_imagePath/hero.png',
          width: 66,
          height: 66,
          excludeFromSemantics: true,
        ),
      ),
      const SizedBox(height: 14),
      Semantics(
        header: true,
        child: const Text(
          '您的数据与隐私',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _ink,
            fontSize: 25,
            height: 1.26,
            letterSpacing: .25,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'PhoneAgent 使用第三方 AI 服务，帮助您处理通话任务、语音及通话翻译。在向相关服务商提供您的信息之前，我们需要征得您的同意。',
        style: TextStyle(color: Color(0xFF3C4046), fontSize: 13, height: 1.5),
      ),
      const SizedBox(height: 14),
      const _SectionTitle('AI 服务商'),
      const SizedBox(height: 8),
      _ProviderCard(compact: compact),
      const SizedBox(height: 23),
      const _SectionTitle('您的信息如何使用'),
      const SizedBox(height: 8),
      const _InformationCard(),
      const SizedBox(height: 18),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 3,
        children: [
          const Text('查看', style: _linkText),
          _link('《隐私政策》', LegalDocument.privacyPolicy),
          const Text('及', style: _linkText),
          _link('《用户协议》', LegalDocument.userAgreement),
        ],
      ),
    ],
  );

  static const _linkText = TextStyle(color: _ink, fontSize: 13, height: 1.5);

  Widget _link(String label, LegalDocument document) => TextButton(
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: const Color(0xFF075BE4),
      textStyle: const TextStyle(
        fontSize: 13,
        height: 1.5,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
      ),
    ),
    onPressed: () => onOpenDocument(document),
    child: Text(label),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: const TextStyle(
        color: _ink,
        fontSize: 14,
        height: 1.35,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _providerBackground,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: EdgeInsets.fromLTRB(0, 10, compact ? 10 : 13, 12),
      child: Column(
        spacing: 14,
        children: [
          _Provider(
            iconColumnWidth: compact ? 39 : 46,
            icon: 'deepseek',
            name: 'DeepSeek',
            purpose: '理解需求、生成电话任务和回复、判断通话结果。',
            data: '任务内容和对话文字，可能包含联系人姓名、号码、预约信息或导入的文档文字。',
          ),
          _Provider(
            iconColumnWidth: compact ? 39 : 46,
            icon: 'volcengine',
            name: '火山引擎（豆包语音）',
            purpose: '语音识别与合成、AI 通话、实时翻译、声音克隆。',
            data: '通话音频、用于声音克隆的录音、待播报文字、任务指令和语言设置。',
          ),
          _Provider(
            iconColumnWidth: compact ? 39 : 46,
            icon: 'qwen',
            name: '通义千问',
            purpose: '任务与文字处理、语音识别与合成、AI 通话、实时翻译、声音克隆、录音转写。',
            data: '任务内容、对话文字、通话音频、用于声音克隆的录音、待播报文字和语言设置。',
          ),
        ],
      ),
    ),
  );
}

class _Provider extends StatelessWidget {
  const _Provider({
    required this.iconColumnWidth,
    required this.icon,
    required this.name,
    required this.purpose,
    required this.data,
  });

  final double iconColumnWidth;
  final String icon, name, purpose, data;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: iconColumnWidth,
        child: Center(
          child: _DisclosureIcon(
            name: icon,
            size: 23,
            background: _providerBackground,
          ),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 23),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  name,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 1),
            Text(
              purpose,
              style: const TextStyle(
                color: Color(0xFF41464B),
                fontSize: 12.5,
                height: 1.43,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '共享数据：$data',
              style: const TextStyle(
                color: Color(0xFF565B63),
                fontSize: 12,
                height: 1.46,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _InformationCard extends StatelessWidget {
  const _InformationCard();

  static const _points = [
    '我们仅向相关服务商提供您所用功能所需的信息。',
    '我们不会出售您的个人信息。',
    '经您单独同意后，我们会将您为声音克隆录制的音频提供给相应的语音服务商，用于创建您的专属音色。',
    '您可以在 App 中查看或删除任务与通话记录。',
  ];

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _informationBackground,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        spacing: 12,
        children: [
          for (final point in _points)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _DisclosureIcon(
                  name: 'verified',
                  size: 18,
                  background: _informationBackground,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    point,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12.5,
                      height: 1.48,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

class _DisclosureIcon extends StatelessWidget {
  const _DisclosureIcon({
    required this.name,
    required this.size,
    required this.background,
  });

  final String name;
  final double size;
  final Color background;

  @override
  Widget build(BuildContext context) => Image.asset(
    '$_imagePath/$name.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    color: background,
    colorBlendMode: BlendMode.multiply,
    excludeFromSemantics: true,
  );
}

class _ConsentActions extends StatelessWidget {
  const _ConsentActions({required this.onAccept, required this.onDecline});

  final VoidCallback? onAccept, onDecline;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Text(
          '点击同意并继续，表示您同意按照上述说明向相关服务商提供信息。',
          style: TextStyle(color: Color(0xFF3D4146), fontSize: 12, height: 1.5),
        ),
      ),
      _button(label: '同意并继续', onPressed: onAccept, primary: true),
      const SizedBox(height: 5),
      _button(label: '不同意并退出', onPressed: onDecline, primary: false),
    ],
  );

  Widget _button({
    required String label,
    required VoidCallback? onPressed,
    required bool primary,
  }) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      backgroundColor: primary ? const Color(0xFF232323) : Colors.transparent,
      disabledBackgroundColor: primary
          ? const Color(0xFF606060)
          : Colors.transparent,
      foregroundColor: primary ? Colors.white : const Color(0xFF31353A),
      disabledForegroundColor: primary
          ? Colors.white70
          : const Color(0xFF73777D),
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: TextStyle(
        fontSize: primary ? 16 : 14,
        fontWeight: primary ? FontWeight.w600 : FontWeight.w400,
        letterSpacing: 0,
      ),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}
