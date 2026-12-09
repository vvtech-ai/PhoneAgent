import '../../../core/network/account_api.dart';
import '../../../core/network/account_session.dart';
import '../domain/call_models.dart';
import '../domain/clone_voice.dart';
import 'api_call_model_repository.dart';

class ApiCloneVoiceRepository
    implements CloneVoiceRepository, CloneVoiceDeletionPort {
  ApiCloneVoiceRepository(this._api);
  final AccountApi _api;
  static const _models = 'api/account/settings/voice-clone/models';

  @override
  Future<void> deleteConfirmed(String provider) async {
    final modelId = _model(provider);
    final result = await _api.request(
      '$_models/$modelId/clone',
      method: 'DELETE',
    );
    if (result != true) throw ApiFailure.invalidResponse;
  }

  static String _model(String provider) {
    if (!supportsCloneVoice(provider)) throw ApiFailure.invalidResponse;
    return normalizeProvider(provider);
  }

  @override
  Future<CloneVoiceSnapshot> load(String provider) async {
    final modelId = _model(provider);
    final matching = (await _catalog())
        .where((item) => normalizeProvider(_text(item, 'modelId')) == modelId)
        .toList();
    if (matching.length != 1) throw ApiFailure.invalidResponse;
    final item = matching.single;
    final current = AccountApi.object(item['current']);
    _checkModel(current, modelId);
    final candidate = item['candidate'] == null
        ? <String, dynamic>{}
        : AccountApi.object(item['candidate']);
    if (candidate.isNotEmpty) _checkModel(candidate, modelId);
    if (item['available'] is! bool) throw ApiFailure.invalidResponse;
    final assetId = _text(current, 'providerAssetId');
    return CloneVoiceSnapshot(
      modelId: modelId,
      pricePoints: _price(item['pricePoints']),
      available: item['available'] as bool,
      currentStatus: _text(current, 'status'),
      currentHasAsset: assetId.isNotEmpty,
      currentAssetId: assetId,
      professionalSettingsAvailable:
          current['professionalSettingsAvailable'] == true,
      unavailableReason: _text(item, 'unavailableReason'),
      candidateStatus: _text(candidate, 'status'),
      candidateBillingStatus: _text(candidate, 'billingStatus'),
    );
  }

  Future<bool> hasReadyClone() async {
    final models = await _catalog();
    for (final item in models) {
      final id = normalizeProvider(_text(item, 'modelId'));
      if (!supportsCloneVoice(id)) continue;
      final current = AccountApi.object(item['current']);
      _checkModel(current, id);
      if (_text(current, 'status').toUpperCase() == 'READY' &&
          _text(current, 'providerAssetId').isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  Future<List<Map<String, dynamic>>> _catalog() async {
    final root = AccountApi.object(await _api.request(_models));
    final list = root['models'];
    if (list is! List) throw ApiFailure.invalidResponse;
    return list.map(AccountApi.object).toList();
  }

  @override
  Future<CallVoiceCatalog> selectConfirmed(String provider) async {
    _model(provider);
    await _api.request(
      'api/account/settings/voice-clone/activate',
      method: 'POST',
      query: {'modelId': provider},
    );
    final voices = await ApiCallModelRepository(_api).loadVoices(provider);
    if (voices.selectionMode.toUpperCase() != 'CLONE') {
      throw ApiFailure.invalidResponse;
    }
    return voices;
  }

  @override
  Future<void> confirmCandidate(String provider) async {
    final modelId = _model(provider);
    final result = AccountApi.object(
      await _api.request('$_models/$modelId/candidate/confirm', method: 'POST'),
    );
    _checkModel(result, modelId);
    // Confirmation activates the candidate on the backend. The controller
    // re-reads voice settings; it never follows this POST with another PUT.
  }

  static int? _price(Object? raw) {
    final value = raw is int
        ? raw
        : raw is String
        ? int.tryParse(raw.trim())
        : null;
    return value != null && value > 0 ? value : null;
  }

  static String _text(Map<String, dynamic> data, String key) =>
      ApiCallModelRepository.text(data, key);
  static void _checkModel(Map<String, dynamic> item, String modelId) {
    if (normalizeProvider(_text(item, 'modelId')) != modelId) {
      throw ApiFailure.invalidResponse;
    }
  }
}
