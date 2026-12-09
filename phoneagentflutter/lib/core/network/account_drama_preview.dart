part of 'account_api.dart';

/// Narrow signed media POST. It cannot invoke selection or parameter writes.
extension AccountDramaPreview on AccountApi {
  Future<Uint8List> previewDramaTag(
    String id,
    String frozenJson, {
    required CancelToken cancellation,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,160}$').hasMatch(id)) {
      throw ApiFailure.invalidResponse;
    }
    final uri = _uri('api/account/settings/voice-clone/drama-tags/$id/preview');
    return _previewCloneWav(uri, frozenJson, cancellation: cancellation);
  }

  Future<Uint8List> previewProfessionalClone(
    String frozenJson, {
    required CancelToken cancellation,
  }) => _previewCloneWav(
    _uri('api/account/settings/voice-clone/professional/parameters/preview'),
    frozenJson,
    cancellation: cancellation,
  );

  Future<Uint8List> _previewCloneWav(
    Uri uri,
    String frozenJson, {
    required CancelToken cancellation,
  }) async {
    final initial = _session.credentials;
    if (initial == null) throw ApiFailure.signedOut;
    if (_owner == null || !_owner.sameLogin(initial)) {
      throw ApiFailure.sessionChanged;
    }
    final timer = Timer(
      const Duration(seconds: 90),
      () => cancellation.cancel(),
    );
    const limit = 10 * 1024 * 1024;
    ResponseBody? openBody;
    Future<Response<Object?>> send(AccountCredentials credentials) => _send(
      uri,
      credentials,
      'POST',
      frozenJson,
      null,
      true,
      responseType: ResponseType.stream,
      transport: _binaryClient,
      cancelToken: cancellation,
      contentHeaders: const {'Accept': 'audio/wav, application/json'},
      onReceiveProgress: (received, total) {
        if (received > limit ||
            total > limit ||
            !initial.sameLogin(_session.credentials)) {
          cancellation.cancel();
        }
      },
    );
    try {
      var response = await send(initial);
      _assertCurrent(initial);
      if (response.statusCode == 401) {
        if (await _streamSignatureRejected(response.data)) {
          throw ApiFailure.rejected;
        }
        final refreshed = await _refresh(initial);
        _assertCurrent(initial);
        if (cancellation.isCancelled) throw ApiFailure.network;
        response = await send(refreshed);
        _assertCurrent(initial);
      }
      final body = response.data;
      if (body is! ResponseBody) throw ApiFailure.invalidResponse;
      openBody = body;
      final type = response.headers
          .value(Headers.contentTypeHeader)
          ?.split(';')
          .first
          .trim()
          .toLowerCase();
      final budget = type == 'application/json' ? 64 * 1024 : limit;
      final declared = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      if (declared != null && (declared < 0 || declared > budget)) {
        throw ApiFailure.invalidResponse;
      }
      final bytes = BytesBuilder(copy: false);
      openBody = null; // await-for owns stream cancellation from this point.
      await for (final chunk in body.stream.timeout(
        const Duration(seconds: 30),
      )) {
        _assertCurrent(initial);
        if (cancellation.isCancelled || bytes.length + chunk.length > budget) {
          throw ApiFailure.network;
        }
        bytes.add(chunk);
      }
      openBody = null;
      _assertCurrent(initial);
      final result = bytes.takeBytes();
      if (declared != null && declared != result.length) {
        throw ApiFailure.invalidResponse;
      }
      if (type == 'application/json') {
        final payload = jsonDecode(utf8.decode(result));
        final code = payload is Map ? payload['code'] : null;
        if (const {
          'AC0001',
          'AC0002',
          'AC0003',
          'AC0004',
          'AC0005',
        }.contains(code)) {
          throw ApiCodeFailure(
            code as String,
            statusCode: response.statusCode ?? 0,
          );
        }
        throw ApiFailure.rejected;
      }
      if (response.statusCode != 200 ||
          !const {'audio/wav', 'audio/x-wav'}.contains(type) ||
          result.length <= 44 ||
          ascii.decode(result.sublist(0, 4), allowInvalid: true) != 'RIFF' ||
          ascii.decode(result.sublist(8, 12), allowInvalid: true) != 'WAVE') {
        throw ApiFailure.invalidResponse;
      }
      return result;
    } on DioException {
      throw ApiFailure.network;
    } on TimeoutException {
      throw ApiFailure.network;
    } finally {
      timer.cancel();
      cancellation.cancel();
      final unused = openBody;
      if (unused != null) await unused.stream.listen((_) {}).cancel();
    }
  }
}
