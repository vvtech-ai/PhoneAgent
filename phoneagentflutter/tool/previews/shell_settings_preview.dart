import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/conversation_providers.dart';
import 'package:phone_agent/app/home_card_preference_providers.dart';
import 'package:phone_agent/app/memory_providers.dart';
import 'package:phone_agent/app/outbound_number_providers.dart';
import 'package:phone_agent/features/home/domain/home_card_preferences.dart';
import 'package:phone_agent/features/memory/domain/account_memory.dart';
import 'package:phone_agent/features/settings/data/preview_outbound_number_repository.dart';

// Retain only for this workbench login, not for the lifetime of a settings page.
// No credentials, production client or persistent storage belong in this port.
final _outboundPreviewProvider = Provider<PreviewOutboundNumberRepository>((
  ref,
) {
  ref.watch(loginEpochProvider);
  return PreviewOutboundNumberRepository();
});

List<Override> shellSettingsOverrides() => [
  outboundNumberRepositoryProvider.overrideWith(
    (ref) => ref.watch(_outboundPreviewProvider),
  ),
];

/// Optional layout-only ports. No real keychain, account API or disk access.
/// A login/account gets its own RAM state, retained across preview routes.
class ShellLayoutPreviewPorts {
  final _preferences = <(String, int?), _HomePreferences>{};
  final _memories = <(String, int?), _LayoutMemory>{};

  List<Override> overrides() => [
    homeCardPreferenceRepositoryProvider.overrideWith((ref) {
      final owner = (
        ref.watch(currentAccountIdProvider),
        ref.watch(loginEpochProvider),
      );
      return _preferences.putIfAbsent(owner, _HomePreferences.new);
    }),
    memoryRepositoryProvider.overrideWith((ref) {
      final owner = (
        ref.watch(currentAccountIdProvider),
        ref.watch(loginEpochProvider),
      );
      return _memories.putIfAbsent(owner, _LayoutMemory.new);
    }),
  ];
}

class _HomePreferences implements HomeCardPreferenceRepository {
  HomeCardPreferences value = const HomeCardPreferences();
  @override
  Future<HomeCardPreferences> read() async => value;
  @override
  Future<void> save(HomeCardPreferences preferences) async {
    value = preferences;
  }
}

class _LayoutMemory implements MemoryRepository {
  bool enabled = true;
  int nextId = 1;
  final entries = [
    MemoryEntry(
      id: 'mock-layout-memory',
      content: 'MOCK 合成记忆，仅用于布局和编辑回调验收。',
      scope: MemoryScope.all,
    ),
  ];
  MemorySnapshot get snapshot => MemorySnapshot(
    enabled: enabled,
    entries: entries,
    skills: const [
      MemorySkill('restaurant-booking', '订餐厅', true),
      MemorySkill('mock-disabled', '合成停用任务', false),
    ],
    usedCharacters: entries.fold(
      0,
      (n, entry) => n + entry.content.runes.length,
    ),
    maxCharacters: 3000,
    maxEntries: 30,
  );
  @override
  Future<MemorySnapshot> load() async => snapshot;
  @override
  Future<MemorySnapshot> apply(MemoryAction action) async {
    switch (action.action) {
      case 'SET_ENABLED':
        enabled = action.enabled!;
        break;
      case 'ADD':
        entries.add(_entry('mock-layout-${nextId++}', action));
        break;
      case 'UPDATE':
        final index = entries.indexWhere((entry) => entry.id == action.id);
        if (index < 0) throw StateError('Synthetic memory no longer exists');
        entries[index] = _entry(action.id!, action);
        break;
      case 'DELETE':
        entries.removeWhere((entry) => entry.id == action.id);
        break;
      case 'CLEAR':
        entries.clear();
        break;
      default:
        throw UnsupportedError('Synthetic action not configured');
    }
    return snapshot;
  }

  MemoryEntry _entry(String id, MemoryAction action) => MemoryEntry(
    id: id,
    content: action.content!,
    scope: action.scope!,
    skillIds: action.skillIds ?? const [],
  );
}
