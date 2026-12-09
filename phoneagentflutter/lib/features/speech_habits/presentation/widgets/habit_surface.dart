import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/design/dou/dou_modal_region.dart';
import '../../../../core/design/native_card_style.dart';
import '../../../../core/design/native_gradient_action.dart';
import '../../../../core/design/native_page_background.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../../core/widgets/route_provider_scope.dart';

const habitBlue = Color(0xff007aff);
const habitMuted = Color(0xff677384);

Future<T?> openHabitPage<T>(BuildContext context, Widget page) {
  final container = ProviderScope.containerOf(context);
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      builder: (_) => RouteProviderScope(container: container, child: page),
    ),
  );
}

Future<T?> showHabitBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = false,
}) => showDouModalBottomSheet<T>(
  context: context,
  builder: builder,
  useRootNavigator: useRootNavigator,
  useSafeArea: true,
  isScrollControlled: true,
  enableDrag: false,
  showDragHandle: false,
  backgroundColor: const Color(0xfff6f6f8),
  barrierColor: const Color(0x61182235),
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
);

class HabitSurface extends StatelessWidget {
  const HabitSurface({
    super.key,
    required this.title,
    required this.children,
    this.header,
    this.trailing,
    this.bottom,
  });

  final String title;
  final List<Widget> children;
  final Widget? header, trailing, bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: NativePageBackground(
      child: SafeArea(
        child: Column(
          children: [
            header ??
                NativePageHeader(
                  title: title,
                  trailing: trailing,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 15, 16, 24),
                children: children,
              ),
            ),
            if (bottom != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: SizedBox(width: double.infinity, child: bottom),
              ),
          ],
        ),
      ),
    ),
  );
}

class HabitCard extends StatelessWidget {
  const HabitCard({
    super.key,
    required this.child,
    this.padding = 16,
    this.color,
    this.onTap,
  });

  final Widget child;
  final double padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: EdgeInsets.all(padding), child: child);
    return DecoratedBox(
      decoration: NativeCardStyle.decoration.copyWith(color: color),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}

class HabitPlayGlyph extends StatelessWidget {
  const HabitPlayGlyph({super.key});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/images/speech_habits/play_rounded.svg',
    width: 28,
    height: 28,
    colorFilter: const ColorFilter.mode(habitBlue, BlendMode.srcIn),
    excludeFromSemantics: true,
  );
}

class HabitButton extends StatelessWidget {
  const HabitButton(
    this.label, {
    super.key,
    this.onPressed,
    this.primary = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) => NativeGradientAction(
    label: label,
    onPressed: onPressed,
    tone: primary ? NativeActionTone.primary : NativeActionTone.secondary,
  );
}

class HabitSectionLabel extends StatelessWidget {
  const HabitSectionLabel(this.label, {super.key, this.action});

  final String label;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 19, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: habitMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (action != null) action!,
      ],
    ),
  );
}

String habitElapsed(int ms) {
  final seconds = ms ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String habitClock(DateTime instant) {
  final local = instant.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

String habitRecordingTitle(DateTime instant) {
  final local = instant.toLocal();
  final now = DateTime.now();
  final today =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final date = today ? '今天' : local.toIso8601String().split('T').first;
  return '$date ${habitClock(instant).substring(0, 5)}';
}

void habitNotice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );

class HabitTransientNotice extends StatefulWidget {
  const HabitTransientNotice({
    required this.message,
    this.style,
    this.startedAt,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final String message;
  final TextStyle? style;
  final DateTime? startedAt;
  final EdgeInsetsGeometry padding;

  @override
  State<HabitTransientNotice> createState() => _HabitTransientNoticeState();
}

class _HabitTransientNoticeState extends State<HabitTransientNotice> {
  static const _duration = Duration(seconds: 3);
  Timer? _dismissal;
  late bool _visible;

  @override
  void initState() {
    super.initState();
    final startedAt = widget.startedAt;
    final remaining = startedAt == null
        ? _duration
        : startedAt.add(_duration).difference(DateTime.now());
    _visible = remaining > Duration.zero;
    if (_visible) {
      _dismissal = Timer(
        remaining > _duration ? _duration : remaining,
        () => setState(() => _visible = false),
      );
    }
  }

  @override
  void dispose() {
    _dismissal?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _visible
      ? Semantics(
          liveRegion: true,
          child: Padding(
            padding: widget.padding,
            child: Text(widget.message, style: widget.style),
          ),
        )
      : const SizedBox.shrink();
}
