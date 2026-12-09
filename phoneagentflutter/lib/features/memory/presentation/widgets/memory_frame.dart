import 'package:flutter/material.dart';

import '../../../../core/design/native_page_header.dart';
import '../../../../core/design/native_card_style.dart';
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';

abstract final class MemoryColors {
  static const background = Color(0xFFF7F8FB),
      text = Color(0xFF0F172A),
      secondary = Color(0xFF8A94A4),
      blue = Color(0xFF1473FF),
      lightBlue = Color(0xFFEAF3FF),
      divider = Color(0xFFEEF0F4),
      red = Color(0xFFEF4444);
}

class MemoryFrame extends StatelessWidget {
  const MemoryFrame({
    super.key,
    required this.title,
    required this.busy,
    required this.body,
    this.action,
    this.error = '',
    this.retryLabel = '重试',
    this.onRetry,
    this.onBack,
    this.extendToBottom = false,
  });
  final String title, error, retryLabel;
  final bool busy, extendToBottom;
  final Widget body;
  final Widget? action;
  final VoidCallback? onRetry, onBack;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      backgroundColor: MemoryColors.background,
      body: NativePageBackground(
        child: SafeArea(
          bottom: !extendToBottom,
          child: Column(
            children: [
              _header(context),
              if (DouLayoutScope.dataOf(context).enabled)
                Expanded(
                  child: NestedScrollView(
                    // The header/more action remains outside the scroll. Error
                    // and body share the remaining viewport instead of splitting
                    // a short keyboard window into two unusable scroll regions.
                    headerSliverBuilder: (_, __) => [
                      if (error.isNotEmpty)
                        SliverToBoxAdapter(child: _errorBanner()),
                    ],
                    body: body,
                  ),
                )
              else ...[
                if (error.isNotEmpty) _errorBanner(),
                Expanded(child: body),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) => NativePageHeader(
    title: title,
    onBack: busy ? null : onBack ?? () => Navigator.maybePop(context),
    trailing: action,
  );

  Widget _errorBanner() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            error,
            style: const TextStyle(fontSize: 13, color: MemoryColors.red),
          ),
        ),
        if (onRetry != null)
          TextButton(
            onPressed: busy ? null : onRetry,
            child: Text(
              retryLabel,
              style: const TextStyle(color: MemoryColors.blue),
            ),
          ),
      ],
    ),
  );
}

class MemoryCard extends StatelessWidget {
  const MemoryCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: NativeCardStyle.decoration,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}
