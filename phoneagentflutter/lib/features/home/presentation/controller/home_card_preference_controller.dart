import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/home_config.dart';
import '../../domain/home_card_preferences.dart';

class HomeCardPreferenceController extends ChangeNotifier {
  HomeCardPreferenceController(this.repository);
  final HomeCardPreferenceRepository repository;
  HomeCardPreferences preferences = const HomeCardPreferences();
  HomeCardPreferences _desired = const HomeCardPreferences();
  HomeCardPreferences? _failed;
  String notice = '';
  bool ready = false, readFailed = false, _closed = false;
  int _revision = 0;
  bool diyBusy = false;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> ensureLoaded() async {
    if (!ready || readFailed) await load();
    if (_closed || readFailed) throw StateError('Home preferences unavailable');
  }

  Future<void> beginDiyUpdate() async {
    if (_closed || diyBusy) throw StateError('Home card update in progress');
    diyBusy = true;
    notifyListeners();
    try {
      await ensureLoaded();
      await _writes;
      if (_closed) throw StateError('Home preferences disposed');
    } catch (_) {
      endDiyUpdate();
      rethrow;
    }
  }

  void endDiyUpdate() {
    diyBusy = false;
    if (!_closed) notifyListeners();
  }

  Future<void> saveDiyOrder(HomeCardPreferences value) async {
    if (_closed) throw StateError('Home preferences disposed');
    await _save(value);
    if (_closed || !identical(preferences, value)) {
      throw StateError('Home card order was not saved');
    }
  }

  Future<void> _load() async {
    final revision = _revision;
    try {
      final stored = await repository.read();
      if (!_closed && revision == _revision) {
        preferences = _desired = stored;
        readFailed = false;
        notice = '';
      }
    } catch (_) {
      if (!_closed && revision == _revision) {
        readFailed = true;
        notice = '首页卡片偏好读取失败，可重试。';
      }
    }
    if (!_closed) {
      ready = true;
      notifyListeners();
    }
  }

  Future<void> visibility(List<HomeCard> cards, String id, bool value) =>
      diyBusy
      ? Future.value()
      : _save(HomeCardPreferencePolicy.visibility(cards, _desired, id, value));
  Future<void> move(List<HomeCard> cards, int from, int to) => diyBusy
      ? Future.value()
      : _save(HomeCardPreferencePolicy.move(cards, _desired, from, to));
  Future<void> reorder(List<HomeCard> cards, List<String> ids) {
    if (diyBusy) return Future.value();
    final available = HomeCardPreferencePolicy.ordered(
      cards,
      _desired,
    ).map((card) => card.id).toSet();
    if (ids.length != available.length ||
        ids.toSet().length != ids.length ||
        !available.containsAll(ids)) {
      return Future.value();
    }
    return _save(_desired.copy(order: List.unmodifiable(ids)));
  }

  Future<void> reset() =>
      diyBusy ? Future.value() : _save(const HomeCardPreferences());
  Future<void> retry() => diyBusy
      ? Future.value()
      : readFailed
      ? load()
      : _failed == null
      ? Future.value()
      : _save(_failed!);
  Future<void> _save(HomeCardPreferences next) {
    if (_closed) return Future.value();
    final revision = ++_revision;
    _desired = next;
    _failed = null;
    notice = '';
    notifyListeners();
    return _writes = _writes.then((_) async {
      if (_closed) return;
      try {
        await repository.save(next);
        if (_closed) return;
        preferences = next;
        if (revision == _revision) {
          readFailed = false;
          notice = '';
        }
      } catch (_) {
        if (!_closed && revision == _revision) {
          _failed = next;
          notice = '设置未保存，请重试';
        }
      }
      if (!_closed) {
        if (revision == _revision) _desired = preferences;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
