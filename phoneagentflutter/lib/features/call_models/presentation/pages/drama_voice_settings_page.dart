import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design/safe_bottom_list_view.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../../core/design/native_notice.dart';
import '../widgets/drama_voice_settings_feedback.dart';
import '../widgets/drama_voice_parameter.dart';
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/native_card_style.dart';
import '../../../../core/design/native_confirmation_dialog.dart';
import '../../domain/drama_voice_settings.dart';
import '../controller/drama_voice_settings_controller.dart';

class DramaVoiceSettingsPage extends StatefulWidget {
  const DramaVoiceSettingsPage({super.key, required this.controller});
  final DramaVoiceSettingsController controller;
  @override
  State<DramaVoiceSettingsPage> createState() => _PageState();
}

class _PageState extends State<DramaVoiceSettingsPage>
    with WidgetsBindingObserver {
  final text = TextEditingController(text: '你好呀，这是我克隆出来的声音，听起来像我吗？');
  final textFocus = FocusNode();
  void dismissKeyboard() => textFocus.unfocus();
  bool allowPop = false, leaving = false, dialog = false, completing = false;
  bool get editable => !completing && c.editable;
  DramaVoiceSettingsController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.load());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also covers another route covering this page, including confirmation UI.
    if (ModalRoute.isCurrentOf(context) == false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          dismissKeyboard();
          dismissNativeNotice(owner: c);
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(c.stopPreview());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    dismissKeyboard();
    textFocus.dispose();
    text.dispose();
    unawaited(c.stopPreview(notify: false));
    super.dispose();
  }

  Future<bool> discard(String message) async {
    if (dialog) return false;
    dismissKeyboard();
    dialog = true;
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => NativeConfirmationDialog(
        title: '放弃未保存的修改？',
        message: message,
        confirmLabel: '放弃修改',
        dismissLabel: '继续编辑',
      ),
    );
    dialog = false;
    return result == true;
  }

  Future<void> back({bool fromCompletion = false}) async {
    dismissKeyboard();
    if (leaving || dialog || c.saving || (completing && !fromCompletion)) {
      return;
    }
    await c.stopPreview();
    if (!mounted) return;
    if (c.pageDirty && !await discard('离开将丢弃尚未保存的配置。')) return;
    if (!mounted) return;
    leaving = true;
    setState(() => allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> reload() async {
    dismissKeyboard();
    if (c.needsRefresh) {
      await c.refreshUncertainSave();
      return;
    }
    if (c.pageDirty && !await discard('重新读取会丢弃未保存的配置。')) return;
    if (mounted) await c.load(discard: true);
  }

  Future<void> complete() async {
    if (completing ||
        leaving ||
        !c.canLoad ||
        c.configuration == null ||
        (c.pageDirty && !c.canSave)) {
      return;
    }
    dismissKeyboard();
    setState(() => completing = true);
    try {
      final saving = c.canSave;
      if (saving && !await c.save()) return;
      if (!mounted ||
          !c.current ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      if (Navigator.of(context).canPop()) {
        await back(fromCompletion: true);
      } else if (saving) {
        showNativeNotice(context, '克隆声音配置已保存', owner: c);
      }
    } finally {
      if (mounted && !leaving) setState(() => completing = false);
    }
  }

  Widget card(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: NativeCardStyle.decoration,
    child: child,
  );
  @override
  Widget build(BuildContext context) => DramaVoiceSettingsFeedback(
    controller: c,
    child: AnimatedBuilder(
      animation: c,
      builder: (context, _) => TooltipVisibility(
        visible: false,
        child: PopScope(
          canPop: allowPop,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(back());
          },
          child: NativePageBackground(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: NativePageAppBar(
                title: '声音设置',
                textScaler: MediaQuery.textScalerOf(context),
                onBack: back,
                trailing: FilledButton(
                  key: const ValueKey('drama-save'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(64, 36),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    backgroundColor: const Color(0xFF0A84FF),
                    disabledBackgroundColor: const Color(0xFFE7EAF0),
                    foregroundColor: Colors.white,
                    disabledForegroundColor: const Color(0xFFABB2BF),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                  ),
                  onPressed:
                      !completing &&
                          (c.canSave ||
                              (c.canLoad &&
                                  c.configuration != null &&
                                  !c.pageDirty))
                      ? complete
                      : null,
                  child: completing || c.saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            semanticsLabel: '正在保存',
                          ),
                        )
                      : const Text(
                          '完成',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              body: SafeArea(
                bottom: false,
                top: false,
                child: SafeBottomListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.manual,
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (c.loading)
                      const Center(child: CircularProgressIndicator()),
                    if (c.error.isNotEmpty || c.needsRefresh)
                      card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.needsRefresh
                                  ? '保存状态尚未确认，请重新读取；草稿会保留。'
                                  : c.error,
                            ),
                            if (c.current)
                              TextButton(
                                onPressed: c.canLoad ? reload : null,
                                child: const Text('重新读取'),
                              ),
                          ],
                        ),
                      ),
                    if (c.configuration != null) ...[
                      const Text(
                        '调整声音参数',
                        style: TextStyle(color: Color(0xFF667085)),
                      ),
                      const SizedBox(height: 16),
                      voiceCard(),
                      if (!c.configuration!.editable)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
                          child: Text(
                            '完成专业训练后，即可调整声音参数。',
                            style: TextStyle(
                              color: Color(0xFF667085),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      parameterCard(),
                      const SizedBox(height: 16),
                      card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              '试听文本',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              '输入想说的话，试听你的声音。',
                              style: TextStyle(
                                color: Color(0xFF667085),
                                fontSize: 13,
                                height: 1.7,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: text,
                              focusNode: textFocus,
                              minLines: 4,
                              maxLines: 6,
                              enabled: editable,
                              decoration: const InputDecoration(
                                filled: true,
                                fillColor: Color(0xFFFBFCFF),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(
                                    color: Color(0xFFE5EBF1),
                                  ),
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(18),
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(18),
                                  ),
                                ),
                              ),
                              onChanged: (_) => c.textChanged(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Widget voiceCard() => card(
    Row(
      children: [
        const Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('我的克隆音色', style: TextStyle(fontWeight: FontWeight.w700)),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFFEDF5FF),
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  child: Text(
                    '克隆成功',
                    style: TextStyle(color: Color(0xFF0874D0), fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          key: const ValueKey('drama-preview'),
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFFEDF5FF),
            foregroundColor: const Color(0xFF0874D0),
            disabledBackgroundColor: const Color(0xFFEEF1F5),
            disabledForegroundColor: const Color(0xFFAAB4C2),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          onPressed: editable
              ? () {
                  if (!editable) return;
                  unawaited(
                    c.phase == DramaPreviewPhase.playing
                        ? c.stopPreview()
                        : c.preview(text.text),
                  );
                }
              : null,
          child: c.generating
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: '正在生成试听',
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      c.phase == DramaPreviewPhase.playing
                          ? Icons.stop
                          : Icons.play_arrow,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(c.phase == DramaPreviewPhase.playing ? '停止' : '试听'),
                  ],
                ),
        ),
      ],
    ),
  );

  Widget parameterCard() => card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        parameter(DramaParameter.sliders[0], showDescription: false),
        separator(),
        parameter(DramaParameter.sliders[1], showDescription: false),
        separator(),
        Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
            title: const Text(
              '高级设置',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            enabled: !completing && !c.generating && !c.saving && !c.loading,
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            textColor: const Color(0xFF0A84FF),
            collapsedTextColor: const Color(0xFF0A84FF),
            iconColor: const Color(0xFF0A84FF),
            collapsedIconColor: const Color(0xFF0A84FF),
            children: [
              for (final p in DramaParameter.sliders.skip(2)) ...[
                parameter(p),
                separator(),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '速度与质量',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DramaVoiceLatencyControl(
                      value: c.draft!.parameters['latency'] as String,
                      onChanged: editable
                          ? (value) {
                              if (!editable) return;
                              c.change('latency', value);
                            }
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget separator() =>
      const Divider(height: 24, thickness: 1, color: Color(0xFFE5EBF1));

  Widget parameter(DramaParameter p, {bool showDescription = true}) =>
      DramaVoiceParameter(
        parameter: p,
        value: (c.draft!.parameters[p.key] as num).toDouble(),
        showDescription: showDescription,
        onChanged: editable
            ? (v) {
                if (editable) c.change(p.key, p.precision == 0 ? v.round() : v);
              }
            : null,
      );
}
