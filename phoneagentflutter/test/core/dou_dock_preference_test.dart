import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/dou_dock_preference_host.dart';
import 'package:phone_agent/core/design/dou/dou_dock_preference.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/auth/domain/auth_session.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/auth/presentation/controller/session_controller.dart';

void main() {
  const scope = ['test', 'https://synthetic.invalid/', 'account-a'];
  testWidgets('late qualification keeps the editor and skips legacy reads', (
    tester,
  ) async {
    final enabled = ValueNotifier(false);
    final controller = DouDockPreferenceController(scope, storage: _Storage());
    addTearDown(enabled.dispose);
    addTearDown(controller.dispose);
    var reads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          douDockPreferenceControllerProvider.overrideWith((ref) {
            reads++;
            return controller;
          }),
        ],
        child: MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: enabled,
            child: const Scaffold(body: TextField()),
            builder: (context, value, child) => DouLayoutScope(
              data: DouLayoutData(enabled: value),
              child: DouDockPreferenceHost(child: child!),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '资格迟到草稿');
    final editor = tester.state<EditableTextState>(find.byType(EditableText));
    expect(reads, 0);
    enabled.value = true;
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(tester.state(find.byType(EditableText)), same(editor));
    expect(editor.widget.controller.text, '资格迟到草稿');
    enabled.value = false;
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(EditableText)), same(editor));
    expect(editor.widget.controller.text, '资格迟到草稿');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final left in [true, false]) {
    test(
      'late load cannot override explicit ${left ? 'left' : 'right'}',
      () async {
        final read = Completer<String?>();
        final storage = _Storage()..onRead = (_) => read.future;
        final controller = DouDockPreferenceController(scope, storage: storage);
        addTearDown(controller.dispose);
        final loading = controller.load();
        controller.setDockLeft(left);
        read.complete(left ? 'right' : 'left');
        await loading;
        await controller.pendingWrites;
        expect(controller.dockLeft.value, left);
        expect(storage.values[controller.key], left ? 'left' : 'right');
      },
    );
  }

  test('only latest overlapping load may publish', () async {
    final first = Completer<String?>(), second = Completer<String?>();
    final storage = _Storage();
    storage.onRead = (_) =>
        storage.reads.length == 1 ? first.future : second.future;
    final controller = DouDockPreferenceController(scope, storage: storage);
    addTearDown(controller.dispose);
    final one = controller.load(), two = controller.load();
    second.complete('left');
    await two;
    first.complete('right');
    await one;
    expect(controller.dockLeft.value, isTrue);
    expect(storage.writes, isEmpty);
  });

  test('rapid dock changes persist serially in user order', () async {
    final first = Completer<void>();
    final storage = _Storage();
    storage.onWrite = (_, _) async {
      if (storage.writes.length == 1) await first.future;
    };
    final controller = DouDockPreferenceController(scope, storage: storage);
    addTearDown(controller.dispose);
    controller.setDockLeft(true);
    controller.setDockLeft(false);
    controller.setDockLeft(true);
    await Future<void>.delayed(Duration.zero);
    expect(controller.dockLeft.value, isTrue);
    expect(storage.writes.map((write) => write.$2), ['left']);
    first.complete();
    await controller.pendingWrites;
    expect(storage.writes.map((write) => write.$2), ['left', 'right', 'left']);
    expect(storage.maxConcurrentWrites, 1);
    expect(storage.values[controller.key], 'left');
  });

  test(
    'read/write failures keep input active and later writes usable',
    () async {
      final storage = _Storage()
        ..onRead = (_) async => throw StateError('read');
      storage.onWrite = (_, _) async {
        if (storage.writes.length == 1) throw StateError('write');
      };
      final controller = DouDockPreferenceController(scope, storage: storage);
      addTearDown(controller.dispose);
      await controller.load();
      controller.setDockLeft(true);
      expect(controller.dockLeft.value, isTrue);
      controller.setDockLeft(false);
      expect(controller.dockLeft.value, isFalse);
      await controller.pendingWrites;
      expect(storage.values[controller.key], 'right');
      expect(storage.maxConcurrentWrites, 1);
    },
  );

  test('dispose rejects late reads and unstarted writes', () async {
    final read = Completer<String?>();
    final storage = _Storage()..onRead = (_) => read.future;
    final controller = DouDockPreferenceController(scope, storage: storage);
    var notifications = 0;
    controller.addListener(() => notifications++);
    final loading = controller.load();
    controller.setDockLeft(true);
    controller.dispose();
    read.complete('right');
    await loading;
    await controller.pendingWrites;
    controller.setDockLeft(false);
    expect(notifications, 1);
    expect(storage.writes, isEmpty);
  });

  test(
    'remount restores local preference only in the same hashed scope',
    () async {
      final storage = _Storage();
      final first = DouDockPreferenceController(scope, storage: storage);
      first.setDockLeft(true);
      await first.pendingWrites;
      first.dispose();
      final restored = DouDockPreferenceController(scope, storage: storage);
      final other = DouDockPreferenceController(const [
        'test',
        'https://synthetic.invalid/',
        'account-b',
      ], storage: storage);
      addTearDown(restored.dispose);
      addTearDown(other.dispose);
      await Future.wait([restored.load(), other.load()]);
      expect(restored.dockLeft.value, isTrue);
      expect(other.dockLeft.value, isFalse);
      expect(restored.key, isNot(other.key));
      expect(restored.key, isNot(contains('account-a')));
    },
  );

  test('invalid preference data falls back to right without writing', () async {
    final storage = _Storage()..onRead = (_) async => 'unexpected';
    final controller = DouDockPreferenceController(scope, storage: storage);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.dockLeft.value, isFalse);
    expect(storage.writes, isEmpty);
  });

  testWidgets('non-DOU host reads no auth or preference providers', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionControllerProvider.overrideWith(
            (_) => throw StateError('auth read'),
          ),
          douDockPreferenceStorageProvider.overrideWith(
            (_) => throw StateError('storage read'),
          ),
        ],
        child: const MaterialApp(
          home: DouLayoutScope(
            data: DouLayoutData(),
            child: DouDockPreferenceHost(child: Text('original')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('original'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('host replaces account owner and ignores old account load', (
    tester,
  ) async {
    final session = _Session();
    final storage = _Storage();
    final reads = <Completer<String?>>[];
    storage.onRead = (_) {
      final pending = Completer<String?>();
      reads.add(pending);
      return pending.future;
    };
    DouDockPreferenceController? current;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionControllerProvider.overrideWith((_) => session),
          douDockPreferenceStorageProvider.overrideWithValue(storage),
        ],
        child: MaterialApp(
          home: DouLayoutScope(
            data: const DouLayoutData(enabled: true),
            child: DouDockPreferenceHost(
              child: Builder(
                builder: (context) {
                  current = DouDockPreferenceScope.maybeOf(context);
                  return Text(
                    current?.dockLeft.value == true ? 'left' : 'right',
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(current, isNull);
    expect(storage.reads, isEmpty);
    session.account('account-a');
    await tester.pumpAndSettle();
    final accountA = current!;
    accountA.setDockLeft(true);
    await tester.pumpAndSettle();
    expect(find.text('left'), findsOneWidget);
    session.account('account-b');
    await tester.pumpAndSettle();
    final accountB = current!;
    expect(accountB, isNot(same(accountA)));
    expect(accountB.key, isNot(accountA.key));
    reads[0].complete('left');
    reads[1].complete('right');
    await tester.pumpAndSettle();
    expect(current, same(accountB));
    expect(find.text('right'), findsOneWidget);
    session.account('account-b');
    await tester.pumpAndSettle();
    expect(current, isNot(same(accountB)));
    expect(current!.key, accountB.key);
    reads[2].complete('left');
    await tester.pumpAndSettle();
    expect(find.text('left'), findsOneWidget);
    session.account(null);
    await tester.pumpAndSettle();
    expect(current, isNull);
    expect(storage.reads.length, 3);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}

class _Storage extends FlutterSecureStorage {
  final values = <String, String>{};
  final reads = <String>[];
  final writes = <(String, String?)>[];
  Future<String?> Function(String)? onRead;
  Future<void> Function(String, String?)? onWrite;
  var _activeWrites = 0, maxConcurrentWrites = 0;

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    reads.add(key);
    return onRead != null ? await onRead!(key) : values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    writes.add((key, value));
    _activeWrites++;
    if (_activeWrites > maxConcurrentWrites) {
      maxConcurrentWrites = _activeWrites;
    }
    try {
      if (onWrite != null) await onWrite!(key, value);
      if (value == null) {
        values.remove(key);
      } else {
        values[key] = value;
      }
    } finally {
      _activeWrites--;
    }
  }
}

class _Session extends SessionController {
  _Session() : super(_SessionStore());
  var _epoch = 0;
  @override
  int? get identityEpoch => state.session == null ? null : _epoch;
  void account(String? id) {
    _epoch++;
    state = SessionState(
      id == null ? SessionPhase.signedOut : SessionPhase.signedIn,
      session: id == null
          ? null
          : AuthSession(
              accountId: id,
              phone: '13800000000',
              accessToken: 'synthetic-token',
            ),
    );
  }
}

class _SessionStore implements SessionStore {
  @override
  Future<AuthSession?> read() async => null;
  @override
  Future<void> write(AuthSession session) async {}
  @override
  Future<void> clear() async {}
}
