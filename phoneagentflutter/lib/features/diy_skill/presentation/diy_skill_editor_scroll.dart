import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class DiySkillScrollAnchor {
  const DiySkillScrollAnchor(this.key, this.top);

  final GlobalKey key;
  final double top;
}

/// Owns presentation navigation across result layout and keyboard resizing.
class DiySkillEditorScroll with WidgetsBindingObserver {
  DiySkillEditorScroll() {
    WidgetsBinding.instance.addObserver(this);
  }

  final creation = ScrollController();
  final review = ScrollController();
  int interaction = 0;
  int _navigation = 0;
  bool _disposed = false;
  bool _scheduled = false;
  VoidCallback? _placement;
  Timer? _settle;

  ScrollController controller(bool reviewing) => reviewing ? review : creation;

  int beginRequest() {
    _cancel();
    return interaction;
  }

  void enterReview() {
    _cancel();
    final expected = interaction;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_current(expected) && review.hasClients) review.jumpTo(0);
    });
  }

  void interacted() {
    interaction++;
    _cancel();
  }

  void _cancel() {
    _navigation++;
    _placement = null;
    _settle?.cancel();
  }

  bool _current(int revision) => !_disposed && revision == interaction;

  DiySkillScrollAnchor? capture(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize
        ? DiySkillScrollAnchor(key, box.localToGlobal(Offset.zero).dy)
        : null;
  }

  void retain(
    bool reviewing,
    DiySkillScrollAnchor? anchor, {
    required int expectedInteraction,
  }) {
    if (anchor == null || !_current(expectedInteraction)) return;
    final scroll = controller(reviewing);
    _place(() {
      if (!scroll.hasClients || !_current(expectedInteraction)) return;
      final box = anchor.key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final delta = box.localToGlobal(Offset.zero).dy - anchor.top;
      final offset = (scroll.offset + delta).clamp(
        scroll.position.minScrollExtent,
        scroll.position.maxScrollExtent,
      );
      if ((offset - scroll.offset).abs() > .5) scroll.jumpTo(offset);
    });
  }

  void reveal(
    GlobalKey key, {
    FocusNode? focus,
    GlobalKey? trailing,
    int? expectedInteraction,
  }) {
    final expected = expectedInteraction ?? interaction;
    if (!_current(expected)) return;
    final navigation = ++_navigation;
    _placement = null;
    _settle?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_current(expected) || navigation != _navigation) return;
      if (key.currentContext == null) return;
      focus?.requestFocus();
      _place(() {
        if (!_current(expected)) return;
        final context = key.currentContext;
        final box = context?.findRenderObject();
        if (context == null || box == null || !box.attached) return;
        final scrollable = Scrollable.maybeOf(context);
        if (scrollable == null) return;
        final position = scrollable.position;
        final viewport = RenderAbstractViewport.of(box);
        final top = viewport.getOffsetToReveal(box, 0).offset - 12;
        var target = top;
        final bottom = trailing?.currentContext?.findRenderObject();
        if (bottom != null && bottom.attached) {
          final end = viewport.getOffsetToReveal(bottom, 1).offset + 12;
          if (end <= top) target = end;
        }
        final offset = target.clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if ((position.pixels - offset).abs() > .5) position.jumpTo(offset);
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _place(VoidCallback placement) {
    _placement = placement;
    _settle?.cancel();
    _settle = Timer(const Duration(seconds: 1), () => _placement = null);
    _schedule();
  }

  void _schedule() {
    if (_disposed || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) _placement?.call();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeMetrics() => _schedule();

  void dispose() {
    _disposed = true;
    _cancel();
    WidgetsBinding.instance.removeObserver(this);
    creation.dispose();
    review.dispose();
  }
}
