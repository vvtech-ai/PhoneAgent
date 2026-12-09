import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../storage/app_local_storage.dart';

/// Account-scoped presentation preference. `false` retains the right dock.
class DouDockPreferenceController extends ValueNotifier<bool> {
  DouDockPreferenceController(
    List<String> scope, {
    this.storage = const AppLocalStorage(
      preference: true,
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
      ),
    ),
  }) : key = 'dou.dock.${sha256.convert(utf8.encode(jsonEncode(scope)))}',
       super(false);

  final String key;
  final FlutterSecureStorage storage;
  int _editRevision = 0, _loadGeneration = 0;
  bool _disposed = false;
  Future<void> _writes = Future.value();

  ValueListenable<bool> get dockLeft => this;

  /// Allows lifecycle owners/tests to await already queued local persistence.
  Future<void> get pendingWrites => _writes;

  Future<void> load() async {
    if (_disposed) return;
    final generation = ++_loadGeneration;
    final revision = _editRevision;
    try {
      final saved = await storage.read(key: key);
      if (_disposed ||
          generation != _loadGeneration ||
          revision != _editRevision) {
        return;
      }
      if (saved == 'left' || saved == 'right') value = saved == 'left';
    } catch (_) {
      // Storage is optional presentation state; input stays usable on failure.
    }
  }

  void setDockLeft(bool left) {
    if (_disposed) return;
    // An explicit right choice must also invalidate an in-flight left read.
    _editRevision++;
    _writes = _writes.then((_) async {
      if (_disposed) return;
      try {
        await storage.write(key: key, value: left ? 'left' : 'right');
      } catch (_) {
        // Keep the current user choice and allow subsequent writes to proceed.
      }
    });
    value = left;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class DouDockPreferenceScope
    extends InheritedNotifier<DouDockPreferenceController> {
  const DouDockPreferenceScope({
    super.key,
    required DouDockPreferenceController? controller,
    required super.child,
  }) : super(notifier: controller);

  static DouDockPreferenceController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DouDockPreferenceScope>()
      ?.notifier;
}
