import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

abstract interface class HabitModelPromptStore {
  Future<bool> wasShown(String owner);
  Future<void> markShown(String owner);
}

/// Keeps the prompt flag inside the current installation's app container.
class AppHabitModelPromptStore implements HabitModelPromptStore {
  const AppHabitModelPromptStore({
    this.directory = getApplicationSupportDirectory,
  });

  final Future<Directory> Function() directory;

  Future<File> _marker(String owner) async {
    final root = await directory();
    final name = sha256.convert(utf8.encode(owner));
    return File.fromUri(root.uri.resolve('habit-model-prompts/$name'));
  }

  @override
  Future<bool> wasShown(String owner) async => (await _marker(owner)).exists();

  @override
  Future<void> markShown(String owner) async {
    await (await _marker(owner)).create(recursive: true);
  }
}
