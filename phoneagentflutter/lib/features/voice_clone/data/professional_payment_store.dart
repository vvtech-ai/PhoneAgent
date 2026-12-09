import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/storage/app_local_storage.dart';
import '../../../core/storage/preference_operation_queue.dart';
import 'api_professional_clone.dart';

typedef PendingProfessionalPayment = ({
  ProfessionalCloneQuote quote,
  String operationId,
});

class ProfessionalPaymentStore {
  ProfessionalPaymentStore(String scope)
    : _key = 'professional-checkout.v2.${sha256.convert(utf8.encode(scope))}';

  final String _key;
  final _storage = const AppLocalStorage();

  Future<PendingProfessionalPayment?> _read() async {
    final value = await _storage.read(key: _key);
    if (value == null) return null;
    final data = jsonDecode(value) as Map<String, dynamic>;
    return (
      quote: ProfessionalCloneQuote(
        data['quote'] as String,
        data['quick'] as int,
        data['training'] as int,
        data['total'] as int,
        false,
        revision: data['revision'] as int,
      ),
      operationId: data['operation'] as String,
    );
  }

  Future<PendingProfessionalPayment?> read() =>
      PreferenceOperationQueue.run(_key, _read);

  Future<void> save(PendingProfessionalPayment payment) =>
      PreferenceOperationQueue.run(_key, () async {
        final pending = await _read();
        if (pending != null && pending.operationId != payment.operationId) {
          throw StateError('请先查询上一笔支付');
        }
        await _storage.write(
          key: _key,
          value: jsonEncode({
            'quote': payment.quote.id,
            'quick': payment.quote.quickPoints,
            'training': payment.quote.trainingPoints,
            'total': payment.quote.totalPoints,
            'revision': payment.quote.revision,
            'operation': payment.operationId,
          }),
        );
      });

  Future<void> clear(String operationId) =>
      PreferenceOperationQueue.run(_key, () async {
        if ((await _read())?.operationId == operationId) {
          await _storage.delete(key: _key);
        }
      });
}
