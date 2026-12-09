import 'dart:ui' show FlutterView;
import '../../../../core/design/dou/dou_message_dock_scope.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import '../../../../core/design/conversation_tokens.dart';

/// Owns presentation scroll placement; it never modifies conversation facts.
class NativeConversationTimeline extends StatefulWidget {
  const NativeConversationTimeline({
    super.key,
    required this.reverse,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(22, 14, 22, 12),
    this.tailRevision,
    this.focusItemKey,
    this.inputRevision,
    this.sentRevision,
    this.presentationOwner,
    this.dismissKeyboardOnPull = false,
  });
  final Object? presentationOwner;
  final bool reverse, dismissKeyboardOnPull;
  final Object? tailRevision;
  final Object? inputRevision, sentRevision;
  final Key? focusItemKey;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  State<NativeConversationTimeline> createState() => _TimelineState();
}

class _TimelineState extends State<NativeConversationTimeline>
    with WidgetsBindingObserver {
  final _scroll = ScrollController();
  final _messagePositions = DouMessageDockController();
  final _itemKeys = <Key, GlobalKey>{};
  int _placementEpoch = 0;
  bool _followingTail = true;
  bool _tailAnimated = false;
  bool _tailRequested = false;
  bool _userScrolling = false;
  bool _placingScroll = false;

  double _keyboardInset = 0;
  double _viewKeyboardInset = 0;
  FlutterView? _view;
  bool get _dou => DouLayoutScope.dataOf(context).enabled;
  bool get _reverse => widget.reverse && !_dou;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _messagePositions.resetOwner(widget.presentationOwner);
    if (widget.focusItemKey != null) _placeTail(animate: false, focus: true);
  }

  @override
  void didChangeMetrics() {
    final view = _view;
    if (view == null) return;
    final inset = view.viewInsets.bottom / view.devicePixelRatio;
    if (inset > _viewKeyboardInset &&
        widget.reverse &&
        (!_dou || _followingTail)) {
      _placeTail(animate: false);
    }
    _viewKeyboardInset = inset;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final view = View.of(context);
    if (!identical(_view, view)) {
      _view = view;
      _viewKeyboardInset = view.viewInsets.bottom / view.devicePixelRatio;
    }
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (inset > _keyboardInset && widget.reverse && (!_dou || _followingTail)) {
      _placeTail(animate: false);
    }
    _keyboardInset = inset;
  }

  @override
  void didUpdateWidget(covariant NativeConversationTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    _messagePositions.resetOwner(widget.presentationOwner);
    if (oldWidget.sentRevision != widget.sentRevision ||
        (_dou &&
            _tailRequested &&
            oldWidget.padding != widget.padding &&
            _followingTail &&
            widget.reverse) ||
        (oldWidget.inputRevision != widget.inputRevision &&
            (!_dou || _followingTail))) {
      _placeTail(animate: false);
    } else if (oldWidget.reverse != widget.reverse ||
        oldWidget.focusItemKey != widget.focusItemKey) {
      _placeTail(animate: false, focus: widget.focusItemKey != null);
    } else if (widget.reverse &&
        oldWidget.tailRevision != widget.tailRevision &&
        _followingTail) {
      _placeTail(animate: true);
    }
  }

  void _placeTail({required bool animate, bool focus = false}) {
    _followingTail = !focus;
    _tailAnimated = animate;
    _tailRequested = !focus;
    final epoch = ++_placementEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _placementEpoch || !_scroll.hasClients) return;
      if (focus && widget.focusItemKey != null) {
        _placeFocusedItem(epoch, animate: animate);
        return;
      }
      final tail = _reverse
          ? _scroll.position.minScrollExtent
          : _scroll.position.maxScrollExtent;
      if (animate && !MediaQuery.disableAnimationsOf(context)) {
        _placingScroll = true;
        _scroll
            .animateTo(
              tail,
              duration: ConversationTokens.motionDuration,
              curve: Curves.easeOut,
            )
            .whenComplete(() {
              if (mounted && epoch == _placementEpoch) _placingScroll = false;
            });
      } else {
        _jumpTo(tail);
      }
    });
  }

  void _jumpTo(double offset) {
    _placingScroll = true;
    try {
      _scroll.jumpTo(offset);
    } finally {
      _placingScroll = false;
    }
  }

  void _placeFocusedItem(
    int epoch, {
    required bool animate,
    bool reset = true,
  }) {
    if (!mounted || epoch != _placementEpoch || !_scroll.hasClients) return;
    final target = _itemKeys[widget.focusItemKey]?.currentContext;
    if (target != null) {
      _placingScroll = true;
      Scrollable.ensureVisible(
        target,
        alignment: _reverse ? 1 : 0,
        duration: animate && !MediaQuery.disableAnimationsOf(context)
            ? ConversationTokens.motionDuration
            : Duration.zero,
        curve: Curves.easeOut,
      ).whenComplete(() {
        if (mounted && epoch == _placementEpoch) _placingScroll = false;
      });
      return;
    }
    // A restored card can be beyond ListView's cache. Build one viewport at a
    // time rather than materializing the entire conversation just to find it.
    final position = _scroll.position;
    final next = reset && position.pixels != position.minScrollExtent
        ? position.minScrollExtent
        : (position.pixels + position.viewportDimension)
              .clamp(position.minScrollExtent, position.maxScrollExtent)
              .toDouble();
    if (next == position.pixels) return;
    _jumpTo(next);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _placeFocusedItem(epoch, animate: animate, reset: false),
    );
  }

  @override
  void dispose() {
    _placementEpoch++;
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _messagePositions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (_dou &&
            notification.depth == 0 &&
            notification is ScrollStartNotification &&
            (!_placingScroll || notification.dragDetails != null)) {
          // System/accessibility scrolling can omit dragDetails and user
          // direction notifications. Only our own placement owns auto-follow.
          _placementEpoch++;
          _placingScroll = false;
          _followingTail = false;
          _tailRequested = false;
        }
        if (_dou &&
            notification.depth == 0 &&
            notification is UserScrollNotification) {
          _userScrolling = notification.direction != ScrollDirection.idle;
        }
        if (notification.depth == 0 &&
            notification is ScrollUpdateNotification &&
            (notification.dragDetails != null || (_dou && _userScrolling))) {
          _placementEpoch++;
          _placingScroll = false;
          _followingTail = _reverse
              ? notification.metrics.extentBefore < 48
              : notification.metrics.extentAfter < 48;
          _tailRequested = _followingTail;
        }
        if (_dou &&
            notification.depth == 0 &&
            notification is ScrollEndNotification &&
            !_placingScroll) {
          _followingTail = notification.metrics.extentAfter < 48;
          _tailRequested = _followingTail;
        }
        return false;
      },
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          // SliverList refines its estimated extent as variable-height cards
          // are laid out. Finish an active tail placement at the real end.
          if (_dou &&
              widget.reverse &&
              _tailRequested &&
              _followingTail &&
              notification.depth == 0 &&
              notification.metrics.extentAfter > .5) {
            _placeTail(animate: _tailAnimated);
            WidgetsBinding.instance.ensureVisualUpdate();
          }
          return false;
        },
        child: DouMessageDockScope(
          controller: _messagePositions,
          child: ListView(
            key: const ValueKey('conversation-timeline'),
            controller: _scroll,
            reverse: _reverse,
            physics: _dou && widget.dismissKeyboardOnPull
                ? const AlwaysScrollableScrollPhysics()
                : null,
            shrinkWrap: !_dou,
            padding: widget.padding,
            children: [
              for (final child
                  in (_dou && widget.reverse
                      ? widget.children.reversed
                      : widget.children))
                if (child.key != null)
                  KeyedSubtree(
                    key: _itemKeys.putIfAbsent(child.key!, () => GlobalKey()),
                    child: child,
                  )
                else
                  child,
            ],
          ),
        ),
      ),
    ),
  );
}
