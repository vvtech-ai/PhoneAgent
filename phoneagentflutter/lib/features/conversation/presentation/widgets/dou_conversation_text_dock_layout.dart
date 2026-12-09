import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/design/conversation_tokens.dart';
import '../../../../core/design/dou/dou_dock_preference.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';

/// Moves only the existing input subtree. Drafts, focus and audio stay with
/// their original owners; a drag offset is never persisted as a dock choice.
class DouConversationTextDockLayout extends StatefulWidget {
  const DouConversationTextDockLayout({
    super.key,
    required this.wide,
    required this.canMove,
    required this.child,
  });

  final bool wide, canMove;
  final Widget child;

  @override
  State<DouConversationTextDockLayout> createState() => _DockState();
}

class _DockState extends State<DouConversationTextDockLayout> {
  final _area = GlobalKey();
  DouDockPreferenceController? _preference;
  bool _localLeft = false;
  double? _startX;
  double _offset = 0, _travel = 0;
  Object? _geometry;

  bool get _left => _preference?.value ?? _localLeft;
  bool get _movable => widget.wide && widget.canMove;
  bool get _dragging => _startX != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final preference = DouDockPreferenceScope.maybeOf(context);
    if (!identical(preference, _preference)) {
      _preference = preference;
      _localLeft = false;
      _cancel();
    }
  }

  @override
  void didUpdateWidget(covariant DouConversationTextDockLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_movable || oldWidget.wide != widget.wide) _cancel();
  }

  void _cancel() {
    _startX = null;
    _offset = 0;
  }

  void _choose(bool left) {
    if (!_movable) return;
    _preference?.setDockLeft(left);
    setState(() {
      _localLeft = left;
      _cancel();
    });
  }

  void _end(DragEndDetails details) {
    if (!_dragging || !_movable) return;
    final box = _area.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) {
      setState(_cancel);
      return;
    }
    final center = box.localToGlobal(Offset(box.size.width / 2, 0)).dx;
    _choose(details.globalPosition.dx < center);
  }

  Widget _handle() => Semantics(
    label: _left ? '输入框停靠右侧' : '输入框停靠左侧',
    button: true,
    enabled: _movable,
    excludeSemantics: true,
    onTap: _movable ? () => _choose(!_left) : null,
    customSemanticsActions: _movable
        ? {
            const CustomSemanticsAction(label: '输入框停靠左侧'): () => _choose(true),
            const CustomSemanticsAction(label: '输入框停靠右侧'): () => _choose(false),
          }
        : null,
    child: GestureDetector(
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: _movable
          ? (details) => setState(() {
              _startX = details.globalPosition.dx;
              _offset = 0;
            })
          : null,
      onHorizontalDragUpdate: _movable
          ? (details) {
              if (_startX == null) return;
              setState(
                () => _offset = (details.globalPosition.dx - _startX!).clamp(
                  _left ? 0.0 : -_travel,
                  _left ? _travel : 0.0,
                ),
              );
            }
          : null,
      onHorizontalDragEnd: _movable ? _end : null,
      onHorizontalDragCancel: () => setState(_cancel),
      child: ExcludeFocus(
        child: IconButton(
          key: const ValueKey('dou-composer-dock'),
          onPressed: _movable ? () => _choose(!_left) : null,
          constraints: const BoxConstraints(minWidth: 90, minHeight: 48),
          icon: Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: _movable
                  ? const Color(0xFFA8B4C5)
                  : const Color(0xFFCBD2DB),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    key: _area,
    builder: (context, constraints) {
      final data = DouLayoutScope.dataOf(context);
      final insets = View.of(context).viewInsets;
      final pane = context
          .dependOnInheritedWidgetOfExactType<DouAvailableSizeScope>()
          ?.size;
      final geometry = (
        constraints.maxWidth,
        pane,
        MediaQuery.sizeOf(context),
        (insets.left, insets.top, insets.right, insets.bottom),
        data.barEdge,
        Object.hashAll(
          data.regions.map((region) => (region.kind, region.rect)),
        ),
      );
      final changed = _geometry != geometry;
      if (changed) {
        _geometry = geometry;
        _cancel();
      }
      final width = widget.wide
          ? constraints.maxWidth.clamp(0.0, 460.0)
          : constraints.maxWidth;
      _travel = (constraints.maxWidth - width).clamp(0.0, double.infinity);
      final target = widget.wide ? (_left ? 0.0 : _travel) + _offset : 0.0;
      final duration =
          _dragging || changed || MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : ConversationTokens.motionDuration;
      return Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): _DockIntent(
            true,
          ),
          SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
              _DockIntent(false),
        },
        child: Actions(
          actions: {
            _DockIntent: CallbackAction<_DockIntent>(
              onInvoke: (intent) {
                _choose(intent.left);
                return null;
              },
            ),
          },
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: target, end: target),
            duration: duration,
            builder: (context, position, child) =>
                Transform.translate(offset: Offset(position, 0), child: child),
            child: Align(
              heightFactor: 1,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: width,
                child: DecoratedBox(
                  key: const ValueKey('dou-composer-surface'),
                  decoration: BoxDecoration(
                    color: _dragging
                        ? const Color(0xFFF9FBFF)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: _dragging
                          ? const Color(0xFFB9C9DC)
                          : Colors.transparent,
                    ),
                    boxShadow: _dragging
                        ? const [
                            BoxShadow(
                              color: Color(0x12243955),
                              blurRadius: 24,
                              offset: Offset(0, 8),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Offstage(
                        offstage: !widget.wide,
                        child: Center(child: _handle()),
                      ),
                      widget.child,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DockIntent extends Intent {
  const _DockIntent(this.left);
  final bool left;
}
