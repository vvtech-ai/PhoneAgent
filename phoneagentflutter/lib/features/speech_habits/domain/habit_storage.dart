class HabitStorageOverview {
  const HabitStorageOverview({
    required this.days,
    required this.totalBytes,
    required this.clearable,
  });

  final int days;
  final int totalBytes;
  final Map<String, int> clearable;

  int get clearableBytes =>
      clearable.values.fold(0, (total, bytes) => total + bytes);
}

typedef HabitStorageCleanup = ({int releasedBytes, bool incomplete});
