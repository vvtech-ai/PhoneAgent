import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../calls/presentation/widgets/dou_call_layout.dart';
import '../../../calls/presentation/widgets/dou_special_safe_area.dart';
import '../widgets/translation_dtmf_pad.dart';
import '../../../../core/design/native_system_chrome.dart';
import '../../../../core/design/android_call_surface.dart';
import '../../../../core/design/ai_content_notice.dart';
import '../../../../core/design/frosted_scroll_frame.dart';
import '../../../../core/design/frosted_page_background.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/translation_call_view.dart';
import '../widgets/translation_call_controls.dart';
import '../widgets/translation_call_identity.dart';
import '../widgets/translation_entered_digits.dart';
import '../widgets/translation_environment_indicator.dart';
import '../widgets/translation_transcript_thread.dart';

class TranslationCallPage extends StatelessWidget {
  const TranslationCallPage({
    super.key,
    required this.state,
    required this.target,
    required this.controls,
    this.previewHeader,
  });
  final TranslationCallView state;
  final String target;
  final TranslationCallControls controls;
  final Widget? previewHeader;
  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: NativeSystemChrome.dark,
    child: AndroidCallSurface(
      backgroundColor: const Color(0xFF1A2C52),
      ownsScaffold: false,
      child: Scaffold(
        backgroundColor: AndroidCallSurface.applies(context)
            ? const Color(0xFF1A2C52)
            : null,
        body: FrostedPageBackground(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0E1A33), Color(0xFF1A2C52)],
          ),
          child: DouLayoutScope.metricsOf(context).enabled
              ? _douBody(context)
              : SafeArea(
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final scale =
                          MediaQuery.textScalerOf(context).scale(14) / 14;
                      final minimumHeight = 520 * scale;
                      if (scale <= 1.5 && bounds.maxHeight >= minimumHeight) {
                        return _frostedBody(context);
                      }
                      return Padding(
                        padding: EdgeInsets.fromLTRB(
                          18,
                          10,
                          18,
                          AiContentNotice.bottomSpacing -
                              AiContentNotice.iosSafeAreaAdjustment(context),
                        ),
                        child: Column(
                          children: [
                            if (previewHeader != null) previewHeader!,
                            Align(
                              alignment: Alignment.centerRight,
                              child: TranslationEnvironmentIndicator(
                                environment: state.environment,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, bounds) => Column(
                                  children: [
                                    Expanded(
                                      child: LayoutBuilder(
                                        builder: (context, constraints) {
                                          // DTMF and preview controls can leave a very short thread
                                          // on compact phones. Keep controls anchored; scroll the
                                          // header with content instead of overflowing the flex.
                                          final scale =
                                              MediaQuery.textScalerOf(context)
                                                  .scale(14) /
                                              14;
                                          if (constraints.maxHeight <
                                              140 * scale) {
                                            if (state.transcripts.isNotEmpty) {
                                              return TranslationTranscriptThread(
                                                transcripts: state.transcripts,
                                                header: TranslationCallIdentity(
                                                  target: target,
                                                  state: state,
                                                ),
                                              );
                                            }
                                            return ListView(
                                              children: [
                                                TranslationCallIdentity(
                                                  target: target,
                                                  state: state,
                                                ),
                                                const SizedBox(height: 16),
                                                if (state.transcripts.isEmpty)
                                                  Text(
                                                    state
                                                            .environment
                                                            .riskMessage
                                                            .isEmpty
                                                        ? '请清晰地说话，翻译内容会实时显示在这里'
                                                        : state
                                                              .environment
                                                              .riskMessage,
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      color: Color(0x8FFFFFFF),
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                              ],
                                            );
                                          }
                                          return Column(
                                            children: [
                                              TranslationCallIdentity(
                                                target: target,
                                                state: state,
                                              ),
                                              const SizedBox(height: 16),
                                              Expanded(
                                                child: state.transcripts.isEmpty
                                                    ? Center(
                                                        child: Text(
                                                          state
                                                                  .environment
                                                                  .riskMessage
                                                                  .isEmpty
                                                              ? '请清晰地说话，翻译内容会实时显示在这里'
                                                              : state
                                                                    .environment
                                                                    .riskMessage,
                                                          textAlign:
                                                              TextAlign.center,
                                                          style: TextStyle(
                                                            color: Color(
                                                              0x8FFFFFFF,
                                                            ),
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                      )
                                                    : TranslationTranscriptThread(
                                                        transcripts:
                                                            state.transcripts,
                                                      ),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                    _controlsForHeight(
                                      context,
                                      bounds.maxHeight,
                                    ),
                                    SizedBox(
                                      height:
                                          7 +
                                          AiContentNotice.iosSafeAreaAdjustment(
                                            context,
                                          ),
                                    ),
                                    const AiContentNotice.dark(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ),
    ),
  );

  Widget _douBody(BuildContext context) {
    final dou = DouLayoutScope.metricsOf(context);
    return DouSpecialSafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          dou.sideRail ? 0 : 18,
          10,
          dou.sideRail ? 0 : 18,
          AiContentNotice.bottomSpacing -
              AiContentNotice.iosSafeAreaAdjustment(context),
        ),
        child: Column(
          children: [
            if (previewHeader != null) previewHeader!,
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) => DouCallLayout(
                  contentPadding: dou.sideRail
                      ? const EdgeInsets.symmetric(horizontal: 18)
                      : EdgeInsets.zero,
                  identity: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: TranslationEnvironmentIndicator(
                          environment: state.environment,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TranslationCallIdentity(target: target, state: state),
                    ],
                  ),
                  transcript: _douTranscript(context, bounds),
                  controlsOwnScroll: dou.sideRail,
                  controls: dou.sideRail
                      ? controls.railActions
                      : controls.actionsOnly,
                  notice: const AiContentNotice.dark(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _douTranscript(BuildContext context, BoxConstraints bounds) => Column(
    children: [
      Expanded(
        child: state.transcripts.isEmpty
            ? SingleChildScrollView(
                child: Text(
                  state.environment.riskMessage.isEmpty
                      ? '请清晰地说话，翻译内容会实时显示在这里'
                      : state.environment.riskMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0x8FFFFFFF),
                    fontSize: 14,
                  ),
                ),
              )
            : TranslationTranscriptThread(transcripts: state.transcripts),
      ),
      if (state.dialPad && DouLayoutScope.metricsOf(context).sideRail)
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: bounds.maxHeight * .55),
          child: SingleChildScrollView(
            primary: false,
            child: TranslationDtmfPad(
              enabled:
                  !state.terminal && !state.stopping && !state.controlsBusy,
              onDigit: controls.onDigit,
              enhanced: false,
            ),
          ),
        ),
    ],
  );

  Widget _frostedBody(BuildContext context) => Column(
    children: [
      if (previewHeader != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
          child: previewHeader!,
        ),
      Expanded(
        child: FrostedScrollFrame(
          connectSurfaces: state.dialPad,
          fadeExtent: 200,
          headerTint: const Color(0xCC0E1A33),
          footerTint: const Color(0xCC1A2C52),
          header: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TranslationEnvironmentIndicator(
                    environment: state.environment,
                  ),
                ),
                const SizedBox(height: 12),
                TranslationCallIdentity(target: target, state: state),
              ],
            ),
          ),
          footer: Padding(
            padding: EdgeInsets.fromLTRB(
              0,
              10,
              0,
              AiContentNotice.bottomSpacing -
                  AiContentNotice.iosSafeAreaAdjustment(context),
            ),
            child: Column(
              mainAxisSize: state.dialPad ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (state.dialPad)
                  Expanded(child: _expandedDialPad())
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: controls.actionsOnly,
                  ),
                SizedBox(
                  height: 7 + AiContentNotice.iosSafeAreaAdjustment(context),
                ),
                const AiContentNotice.dark(),
              ],
            ),
          ),
          bodyBuilder: (context, covered) => state.transcripts.isEmpty
              ? Padding(
                  padding: covered,
                  child: Center(
                    child: Text(
                      state.environment.riskMessage.isEmpty
                          ? '请清晰地说话，翻译内容会实时显示在这里'
                          : state.environment.riskMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0x8FFFFFFF),
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              : TranslationTranscriptThread(
                  transcripts: state.transcripts,
                  contentPadding: EdgeInsets.fromLTRB(
                    18,
                    covered.top + 10,
                    18,
                    covered.bottom + 10,
                  ),
                ),
        ),
      ),
    ],
  );

  Widget _expandedDialPad() => CustomScrollView(
    reverse: true,
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(child: controls.expandedPadActions),
      ),
      SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Center(child: TranslationEnteredDigits(value: state.dtmf)),
        ),
      ),
    ],
  );

  Widget _controlsForHeight(BuildContext context, double height) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final actions = controls.actionsOnly;
    if (scale <= 1.5 && height >= 480) return actions;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: (height - 80 * scale).clamp(0.0, height),
      ),
      child: SingleChildScrollView(
        reverse: true,
        primary: false,
        child: actions,
      ),
    );
  }
}
