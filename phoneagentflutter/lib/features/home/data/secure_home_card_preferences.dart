import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/storage/app_local_storage.dart';
import '../domain/home_card_preferences.dart';

class SecureHomeCardPreferences implements HomeCardPreferenceRepository {
  SecureHomeCardPreferences(
    List<String> scope, {
    this.storage = const AppLocalStorage(
      preference: true,
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
      ),
    ),
  }) : key = 'home.cards.${sha256.convert(utf8.encode(jsonEncode(scope)))}';
  final String key;
  final FlutterSecureStorage storage;
  @override
  Future<HomeCardPreferences> read() async {
    final raw = await storage.read(key: key);
    if (raw == null) return const HomeCardPreferences();
    final value = jsonDecode(raw);
    if (value is! Map ||
        value['order'] is! List ||
        value['visibility'] is! Map ||
        (value['order'] as List).any((v) => v is! String) ||
        (value['visibility'] as Map).entries.any(
          (e) => e.key is! String || e.value is! bool,
        )) {
      throw const FormatException('Invalid home preference');
    }
    final initialized = value['diyOrderInitialized'];
    final pending = value['diyChange'];
    if (initialized != null && initialized is! bool) {
      throw const FormatException('Invalid DIY ordering marker');
    }
    if (pending != null &&
        (pending is! Map ||
            pending['skillId'] is! String ||
            pending['cardId'] is! String ||
            pending['visible'] is! bool ||
            pending['order'] is! List ||
            (pending['order'] as List).any((id) => id is! String))) {
      throw const FormatException('Invalid DIY home change');
    }
    return HomeCardPreferences(
      diyOrderInitialized: initialized as bool? ?? false,
      diyChange: pending == null
          ? null
          : DiyHomeChange(
              skillId: pending['skillId'] as String,
              cardId: pending['cardId'] as String,
              visible: pending['visible'] as bool,
              order: List.unmodifiable(
                (pending['order'] as List).cast<String>(),
              ),
            ),
      order: (value['order'] as List).cast<String>(),
      visibility: (value['visibility'] as Map).cast<String, bool>(),
    );
  }

  @override
  Future<void> save(HomeCardPreferences preferences) => storage.write(
    key: key,
    value: jsonEncode({
      'order': preferences.order,
      'visibility': preferences.visibility,
      'diyOrderInitialized': preferences.diyOrderInitialized,
      if (preferences.diyChange case final change?)
        'diyChange': {
          'skillId': change.skillId,
          'cardId': change.cardId,
          'visible': change.visible,
          'order': change.order,
        },
    }),
  );
}
