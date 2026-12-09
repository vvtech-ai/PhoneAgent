import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../../tool/previews/shell_preview.dart';
import '../../../tool/previews/shell_settings_preview.dart';
import '../../support/pump_ui_transitions.dart';

void main() {
  testWidgets('isolated preview overrides share the formal app container', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(
      ShellPreviewPage(
        dockPreferenceStorage: _Memory(),
        layoutPorts: ShellLayoutPreviewPorts(),
      ),
    );
    await tester.pumpUntilUiSettled();
    expect(find.text('PhoneAgent'), findsWidgets);
    expect(find.text('设置'), findsWidgets);
    await tester.tap(find.text('设置').last);
    await tester.pumpUntilUiSettled();
    await tester.tap(find.text('Skill 卡片'));
    await tester.pumpUntilUiSettled();
    final restore = find.byKey(const Key('skill-restore'));
    expect(tester.widget<TextButton>(restore).onPressed, isNotNull);
    await tester.tap(restore);
    await tester.pumpUntilUiSettled();
    expect(find.text('恢复默认设置？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpUntilUiSettled();
    expect(find.text('恢复默认设置？'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}

class _Memory extends FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => null;
}
