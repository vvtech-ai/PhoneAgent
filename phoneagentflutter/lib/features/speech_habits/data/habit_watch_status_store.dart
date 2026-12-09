import '../../../core/storage/app_local_storage.dart';
import '../../../core/storage/preference_operation_queue.dart';
import '../domain/habit_library.dart';

/// Stores the menu's last confirmed installation status on this device.
class HabitWatchStatusStore {
  const HabitWatchStatusStore(this.owner);

  final String owner;
  static const _storage = AppLocalStorage(preference: true);
  String get _key => 'phoneagent.habit-watch-status.v1.$owner';

  Future<HabitWatchConnection?> read() =>
      PreferenceOperationQueue.run(_key, () async {
        final value = await _storage.read(key: _key);
        return switch (value) {
          'unpaired' => HabitWatchConnection.unpaired,
          'missingApp' => HabitWatchConnection.missingApp,
          'connected' => HabitWatchConnection.connected,
          _ => null,
        };
      });

  Future<void> write(HabitWatchConnection status) =>
      PreferenceOperationQueue.run(
        _key,
        () => _storage.write(key: _key, value: status.name),
      );
}
