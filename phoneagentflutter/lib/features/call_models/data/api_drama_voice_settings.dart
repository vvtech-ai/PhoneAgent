import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/account_api.dart';
import '../domain/drama_voice_settings.dart';

class ApiDramaVoiceSettings implements DramaVoiceSettingsRepository {
  ApiDramaVoiceSettings(this.api);

  static const _path =
      'api/account/settings/voice-clone/professional/parameters';
  static const _codes = {'AC0001', 'AC0002', 'AC0003', 'AC0004', 'AC0005'};
  final AccountApi api;
  CancelToken? _preview;

  @override
  Future<DramaVoiceConfiguration> load(String modelId) async => parse(
    await api.request(_path, query: {'modelId': modelId}, exposedCodes: _codes),
    modelId,
  );

  static DramaVoiceConfiguration parse(Object? raw, String modelId) {
    final row = AccountApi.object(raw);
    final editable = row['editable'];
    final version = row['rowVersion'];
    if (row['modelId'] != modelId ||
        editable is! bool ||
        (version != null && (version is! int || version < 0))) {
      throw const FormatException('Invalid clone configuration identity');
    }
    DramaDraft draft(String field) =>
        DramaDraft(Map<String, Object>.from(AccountApi.object(row[field])));
    return DramaVoiceConfiguration(
      modelId: modelId,
      editable: editable,
      rowVersion: version as int?,
      value: draft('parameters'),
      defaults: draft('defaults'),
    );
  }

  @override
  Future<DramaVoiceConfiguration> save(
    DramaVoiceConfiguration configuration,
    DramaDraft draft,
  ) async {
    final result = parse(
      await api.request(
        _path,
        method: 'PUT',
        body: {
          'modelId': configuration.modelId,
          'rowVersion': configuration.rowVersion,
          'parameters': draft.parameters,
        },
        exposedCodes: _codes,
      ),
      configuration.modelId,
    );
    if (result.rowVersion != (configuration.rowVersion ?? -1) + 1 ||
        !result.value.same(draft)) {
      throw const FormatException('Unconfirmed clone configuration update');
    }
    return result;
  }

  @override
  Future<Uint8List> preview(
    DramaVoiceConfiguration configuration,
    DramaDraft draft,
    String text,
  ) {
    cancelPreview();
    final cancellation = _preview = CancelToken();
    return api.previewProfessionalClone(
      jsonEncode({
        'modelId': configuration.modelId,
        'text': text,
        'parameters': draft.parameters,
      }),
      cancellation: cancellation,
    );
  }

  @override
  void cancelPreview() {
    _preview?.cancel();
    _preview = null;
  }
}
