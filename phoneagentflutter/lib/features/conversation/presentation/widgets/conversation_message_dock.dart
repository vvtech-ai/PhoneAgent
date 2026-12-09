import 'package:flutter/widgets.dart';
import '../../../../core/design/dou/dou_message_dock.dart';
import '../../../../core/design/dou/dou_message_dock_scope.dart';
import '../../domain/conversation_messages.dart';
import 'conversation_timeline_attachment.dart';

/// Projection of existing message capabilities. No pending/selection/media owner.
class ConversationMessageDock extends StatelessWidget {
  const ConversationMessageDock({
    super.key,
    required this.message,
    required this.child,
    this.streaming = false,
    this.gesturesEnabled = true,
    this.splitParts = false,
  });
  final ConversationMessage message;
  final Widget child;
  final bool streaming, gesturesEnabled;
  final bool splitParts;
  bool get _interactive =>
      message.options.isNotEmpty ||
      message.confirmation != null ||
      message.batchConfirmation != null ||
      message.receipt != null ||
      message.batchReceipt != null ||
      message.artifact != null ||
      message.document != null ||
      message.toolCard != null ||
      (!streaming &&
          message.questions == null &&
          message.thinking == null &&
          message.role != MessageRole.notice &&
          message.text.trim().isNotEmpty);
  double get _width {
    if (message.document != null ||
        message.batchReceipt != null ||
        message.batchConfirmation != null) {
      return 308;
    }
    if (message.receipt != null ||
        message.confirmation != null ||
        message.artifact != null) {
      return 280;
    }
    if (message.options.isNotEmpty) {
      return message.optionsTitleVisible ? 284 : 260;
    }
    if (message.toolCard != null) return 270;
    return message.role == MessageRole.user ? 220 : 260;
  }

  @override
  Widget build(BuildContext context) => splitParts
      ? _MessageParts(owner: this, child: child)
      : DouMessageDock(
          identity: ('message', message.id),
          preferredWidth: _width,
          interactive: _interactive,
          gesturesEnabled: gesturesEnabled,
          defaultSide: message.role == MessageRole.user
              ? DouMessageSide.right
              : DouMessageSide.left,
          child: child,
        );
}

class _MessageParts extends InheritedWidget {
  const _MessageParts({required this.owner, required super.child});
  final ConversationMessageDock owner;
  @override
  bool updateShouldNotify(_MessageParts old) => old.owner != owner;
}

/// A stable visual sub-identity, independent of its parent ledger message.
/// Sibling bubbles, recordings and feedback never share the same drag position.
class ConversationMessagePart extends StatelessWidget {
  const ConversationMessagePart({
    super.key,
    required this.part,
    required this.child,
    this.width,
  });
  final Object part;
  final Widget child;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final owner = context
        .dependOnInheritedWidgetOfExactType<_MessageParts>()
        ?.owner;
    if (owner == null) return child;
    return DouMessageDock(
      identity: ('message', owner.message.id, part),
      preferredWidth: width ?? owner._width,
      interactive: owner._interactive,
      gesturesEnabled: owner.gesturesEnabled,
      defaultSide: owner.message.role == MessageRole.user
          ? DouMessageSide.right
          : DouMessageSide.left,
      child: child,
    );
  }
}

Widget dockConversationAttachment(
  ConversationTimelineAttachment attachment, {
  required bool gesturesEnabled,
}) => DouMessageDock(
  identity: ('attachment', attachment.id),
  preferredWidth: 308,
  defaultSide: DouMessageSide.right,
  gesturesEnabled: gesturesEnabled,
  bottomGap: 12,
  child: attachment.child,
);

Widget dockConversationOpening(
  String sessionId,
  String text,
  Widget child, {
  required bool gesturesEnabled,
}) => ConversationMessageDock(
  key: const ValueKey('conversation-entry-opening'),
  message: ConversationMessage(
    id: 'entry-opening:$sessionId',
    role: MessageRole.assistant,
    text: text,
  ),
  gesturesEnabled: gesturesEnabled,
  child: child,
);
