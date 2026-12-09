import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/network/account_session.dart';
import '../../../voice_clone/domain/clone_preview_player.dart';
import '../../domain/drama_voice_settings.dart';

enum DramaPreviewPhase { idle, loading, playing }

class DramaVoiceSettingsController extends ChangeNotifier {
  DramaVoiceSettingsController({
    required this.repository,
    required this.player,
    required this.modelId,
    required this.isCurrent,
    required this.checkAvailable,
  });
  final DramaVoiceSettingsRepository repository;
  final ClonePreviewPlayer player;
  final String modelId;
  final bool Function() isCurrent;
  final Future<bool> Function() checkAvailable;
  DramaVoiceConfiguration? configuration;
  DramaDraft? draft;
  bool saving = false, needsRefresh = false;
  bool get generating => phase == DramaPreviewPhase.loading;
  bool get canLoad => current && !loading && !saving && !generating;
  bool get editable => canLoad && configuration?.editable == true;
  String error = '';
  bool loading = false, _closed = false, _assetUnavailable = false;
  int _load = 0, _preview = 0;
  Future<void> _stop = Future.value();
  _DramaPreviewCache? _audioCache;
  DramaPreviewPhase phase = DramaPreviewPhase.idle;
  bool get current => !_closed && !_assetUnavailable && isCurrent();
  bool get pageDirty => draft != null && !draft!.same(configuration!.value);
  bool get canSave => editable && !needsRefresh && pageDirty;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> load({bool discard = false}) async {
    if (!canLoad || (pageDirty && !discard)) return;
    final token = ++_load;
    loading = true;
    _audioCache = null;
    error = '';
    _changed();
    try {
      await stopPreview();
      final value = await repository.load(modelId);
      if (!current || token != _load) return;
      configuration = value;
      draft = value.value;
      needsRefresh = false;
    } catch (e) {
      if (current && token == _load) error = _message(e, '配置读取失败，请重试');
    } finally {
      if (!_closed && token == _load) {
        loading = false;
        _changed();
      }
    }
  }

  void change(String key, Object value) {
    if (!editable || draft == null) return;
    final next = draft!.change(key, value);
    if (next.same(draft!)) return;
    _audioCache = null;
    unawaited(stopPreview());
    draft = next;
    error = '';
    _changed();
  }

  void restore() {
    if (!editable || configuration == null) return;
    _audioCache = null;
    unawaited(stopPreview());
    draft = configuration!.defaults;
    error = '';
    _changed();
  }

  void textChanged() {
    if (!editable) return;
    _audioCache = null;
    unawaited(stopPreview());
  }

  /// One explicit PUT; uncertain outcomes are read back, never auto-resubmitted.
  Future<bool> save() async {
    if (!canSave) return false;
    final target = configuration!, value = draft!;
    final token = ++_load;
    saving = true;
    error = '';
    _changed();
    try {
      await stopPreview();
      if (!current || token != _load) return false;
      final result = await repository.save(target, value);
      if (!current || token != _load) return false;
      _saved(result);
      return true;
    } catch (e) {
      if (!current || token != _load) return false;
      final conflict =
          e is ApiCodeFailure && {'AC0004', 'AC0005'}.contains(e.code);
      if (e is! ApiCodeFailure || conflict) {
        needsRefresh = true;
        try {
          final latest = await repository.load(modelId);
          if (!current || token != _load) return false;
          if (!conflict &&
              latest.rowVersion != null &&
              latest.value.same(value)) {
            _saved(latest);
            return true;
          }
          _merge(latest);
          needsRefresh = false;
        } catch (_) {
          if (!current || token != _load) return false;
          error = '保存结果尚未确认，请重新读取后再保存；草稿已保留';
          return false;
        }
      }
      error = conflict
          ? '配置已变化，已读取最新版本；请核对草稿后再次保存'
          : e is ApiCodeFailure
          ? _message(e, '保存失败，请重试')
          : '未确认保存成功，已读取最新状态；请核对后重试';
      return false;
    } finally {
      if (!_closed && token == _load) {
        saving = false;
        _changed();
      }
    }
  }

  Future<void> refreshUncertainSave() async {
    if (!canLoad || !needsRefresh) return;
    final token = ++_load;
    loading = true;
    _changed();
    try {
      await stopPreview();
      final latest = await repository.load(modelId);
      if (!current || token != _load) return;
      _merge(latest);
      needsRefresh = false;
      error = '已读取最新状态，草稿已保留；请核对后保存';
    } catch (_) {
      if (current && token == _load) error = '读取失败，草稿已保留，请重试';
    } finally {
      if (!_closed && token == _load) {
        loading = false;
        _changed();
      }
    }
  }

  void _merge(DramaVoiceConfiguration latest) {
    _audioCache = null;
    configuration = latest;
  }

  void _saved(DramaVoiceConfiguration result) {
    _merge(result);
    draft = result.value;
    needsRefresh = false;
  }

  Future<void> stopPreview({bool notify = true}) {
    ++_preview;
    repository.cancelPreview();
    phase = DramaPreviewPhase.idle;
    _stop = _stop.catchError((Object _) {}).then((_) => player.stop());
    if (notify) _changed();
    return _stop.catchError((Object _) {
      if (notify && current) {
        error = '无法停止试听，请稍后重试';
        _changed();
      }
    });
  }

  Future<void> preview(String text) async {
    if (!editable || configuration == null || phase != DramaPreviewPhase.idle) {
      return;
    }
    if (text.trim().isEmpty || text.runes.length > 500) {
      error = '请输入1～500字的试听文本';
      _changed();
      return;
    }
    // Freeze all input before waiting for native release; edits invalidate token.
    final target = configuration!, value = draft!;
    final token = ++_preview;
    phase = DramaPreviewPhase.loading;
    error = '';
    _changed();
    try {
      await _stop;
      if (!current || token != _preview) return;
      await player.stop();
      if (!current || token != _preview) return;
      final available = await checkAvailable();
      if (!current || token != _preview) return;
      if (!available) {
        _audioCache = null;
        _assetUnavailable = true;
        phase = DramaPreviewPhase.idle;
        error = '当前克隆音色已不可用，请返回后刷新';
        _changed();
        return;
      }
      final cached = _audioCache;
      final audio = cached != null && cached.matches(target, value, text)
          ? cached.audio
          : await repository.preview(target, value, text);
      if (!current || token != _preview) return;
      // Only a successful, still-current synthesis can enter the one-item cache.
      // The controller's lifetime and isCurrent bind it to this page/owner/clone.
      _audioCache = _DramaPreviewCache(target, value, text, audio);
      phase = DramaPreviewPhase.playing;
      _changed();
      await player.play(audio);
    } catch (e) {
      if (current && token == _preview) error = _message(e, '试听失败，请重试');
    } finally {
      if (current && token == _preview) {
        phase = DramaPreviewPhase.idle;
        _changed();
      }
    }
  }

  String _message(Object e, String fallback) {
    if (e is ApiCodeFailure) {
      return switch (e.code) {
        'AC0001' => '试听参数不合法，请检查输入',
        'AC0002' => '登录已失效，请重新登录',
        'AC0003' => '没有权限试听当前音色',
        'AC0004' => '配置已失效，请重新读取',
        'AC0005' => '当前克隆不可用或配置已变化，请返回后刷新',
        _ => fallback,
      };
    }
    return fallback;
  }

  void invalidate() {
    _audioCache = null;
    if (_closed) return;
    ++_load;
    loading = saving = false;
    unawaited(stopPreview());
    configuration = null;
    draft = null;
    error = '会话或音色已变化，请返回后重新进入';
    _changed();
  }

  @override
  void dispose() {
    _audioCache = null;
    _closed = true;
    ++_load;
    ++_preview;
    repository.cancelPreview();
    unawaited(
      _stop
          .catchError((Object _) {})
          .then((_) => player.close())
          .catchError((Object _) {}),
    );
    super.dispose();
  }
}

/// Bounded to one validated WAV (network limit: 10 MiB), never persisted.
class _DramaPreviewCache {
  _DramaPreviewCache(this.configuration, this.draft, this.text, this.audio);
  final DramaVoiceConfiguration configuration;
  final DramaDraft draft;
  final String text;
  final Uint8List audio;
  bool matches(
    DramaVoiceConfiguration target,
    DramaDraft value,
    String input,
  ) =>
      text == input &&
      configuration.modelId == target.modelId &&
      configuration.rowVersion == target.rowVersion &&
      draft.same(value);
}
