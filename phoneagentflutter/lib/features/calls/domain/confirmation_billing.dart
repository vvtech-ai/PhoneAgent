import 'dart:convert';

import '../../call_models/domain/call_model_price.dart';
import 'call_launch_request.dart';
import '../../conversation/domain/conversation_messages.dart';

abstract interface class ConfirmationBillingStore {
  Future<ConfirmationBillingSnapshot> resolve(
    ConfirmationBillingRequest request,
    ConfirmationBillingSnapshot current, {
    Future<ConfirmationBillingSnapshot> Function()? capture,
  });
}

class ConfirmationBillingSnapshot {
  const ConfirmationBillingSnapshot({
    this.modelId,
    this.modelTitle,
    this.availableBalance,
    this.price,
  }) : hasSnapshot = true;
  const ConfirmationBillingSnapshot.missing()
    : modelId = null,
      modelTitle = null,
      availableBalance = null,
      price = null,
      hasSnapshot = false;
  final bool hasSnapshot;
  final String? modelId, modelTitle;
  final int? availableBalance;
  final CallModelPrice? price;
  Map<String, Object?> toJson() => {
    if (modelId != null) 'modelId': modelId,
    'modelTitle': modelTitle,
    'availableBalance': availableBalance,
    if (price != null) 'price': price!.toJson(),
  };
  factory ConfirmationBillingSnapshot.fromJson(Object? value) {
    if (value is! Map) throw const FormatException('Invalid billing snapshot');
    final model = value['modelTitle'],
        balance = value['availableBalance'],
        id = value['modelId'];
    if ((id != null && (id is! String || id.isEmpty || id.length > 256)) ||
        (model != null && (model is! String || model.length > 256)) ||
        (balance != null &&
            (balance is! int || balance.abs() > 9007199254740991))) {
      throw const FormatException('Invalid billing snapshot fields');
    }
    return ConfirmationBillingSnapshot(
      modelTitle: model as String?,
      modelId: id as String?,
      availableBalance: balance as int?,
      price: value.containsKey('price')
          ? CallModelPrice.fromJson(value['price'])
          : null,
    );
  }
  // 仅旧格式卡按原显示规则读取，不能作为新卡或实时准入的报价来源。
  int get firstMinute =>
      price?.firstMinutePoints ?? _legacyFirstMinute(modelTitle);
  int get sixSeconds => price?.blockPoints ?? firstMinute ~/ 10;
  String get firstPeriodLabel => price?.firstPeriodLabel ?? '接通后首分钟';
  String get blockLabel => price?.blockLabel ?? '之后每 6 秒';
  String get footer => '模型倍率已计入 · 未接通不扣 · 多路外呼每一路单独计费';
  String get rateText =>
      '$firstPeriodLabel $firstMinute 积分，$blockLabel $sixSeconds 积分\n'
      '$footer';
  List<String> notices(int recipients) {
    final balance = availableBalance;
    if (balance == null) return const [];
    final count = recipients < 1 ? 1 : recipients;
    if (balance < firstMinute * count) {
      return count > 1
          ? ['多路积分不足', '当前积分不足以呼叫全部联系人。请减少联系人或补充积分后再试。']
          : ['当前积分不足以发起本次通话。请补充积分后再试。'];
    }
    final twoMinutes =
        price?.pointsForDuration(120000) ?? firstMinute + 10 * sixSeconds;
    if (balance < twoMinutes * count) {
      return [count > 1 ? '当前积分预计支持每通通话不足2分钟。' : '当前积分预计支持本次通话不足2分钟。'];
    }
    return const [];
  }
}

int _legacyFirstMinute(String? model) {
  final title = (model ?? '').trim().toUpperCase();
  if (title.contains('3.0') || title.contains('3_0') || title.contains('V3')) {
    return 150;
  }
  if (title.contains('DOUBAO') || title.contains('SEEDUPLEX')) return 110;
  return 100;
}

class ConfirmationBillingRequest {
  ConfirmationBillingRequest(
    this.sessionId,
    Iterable<String> aliases, {
    this.captureCurrent = true,
  }) : aliases = List.unmodifiable(
         aliases.where((s) => s.trim().isNotEmpty).toSet(),
       );
  final String sessionId;
  final List<String> aliases;
  final bool captureCurrent;
  String get identity => jsonEncode([sessionId, aliases, captureCurrent]);
  static ConfirmationBillingRequest forMessage(
    String sessionId,
    ConversationMessage message,
    int ordinal, {
    bool captureCurrent = true,
  }) {
    final confirmation = message.confirmation!;
    final source = confirmation.sourceSpec;
    final request = CallLaunchRequest(
      sessionId: sessionId,
      toolId: message.toolCallId ?? '',
      commandId: message.commandId ?? '',
      ordinal: ordinal,
      spec: {
        ...source,
        'targetName': confirmation.targetName,
        'phoneNumber': confirmation.phoneNumber,
        'primaryGoal': confirmation.primaryGoal,
        'summaryLines': source['summaryLines'] ?? confirmation.summaryLines,
        if (confirmation.fromBatchTool)
          'recipientCount': confirmation.recipientCount,
      },
    );
    return ConfirmationBillingRequest(
      sessionId,
      request.aliases,
      captureCurrent: captureCurrent,
    );
  }

  static bool currentBatch(
    ConversationMessage message,
    List<ConversationMessage> messages,
  ) {
    if (message.batchConfirmation?.capturesBilling != true) return false;
    return messages.reversed
            .where(
              (m) =>
                  m.confirmation != null ||
                  m.batchConfirmation != null ||
                  m.receipt != null ||
                  m.batchReceipt != null,
            )
            .firstOrNull
            ?.id ==
        message.id;
  }

  @override
  bool operator ==(Object other) =>
      other is ConfirmationBillingRequest && identity == other.identity;
  @override
  int get hashCode => identity.hashCode;
}
