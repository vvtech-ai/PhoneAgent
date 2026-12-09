import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/conversation_providers.dart';
import 'package:phone_agent/app/home_card_preference_providers.dart';
import 'package:phone_agent/app/memory_providers.dart';
import 'package:phone_agent/features/home/domain/home_card_preferences.dart';
import 'package:phone_agent/features/memory/domain/account_memory.dart';
import '../../tool/previews/shell_settings_preview.dart';

void main() {
  test(
    'layout ports retain RAM routes and isolate account and login owner',
    () async {
      final ports = ShellLayoutPreviewPorts();
      ProviderContainer create(String account, int epoch) => ProviderContainer(
        overrides: [
          currentAccountIdProvider.overrideWithValue(account),
          loginEpochProvider.overrideWithValue(epoch),
          ...ports.overrides(),
        ],
      );
      final first = create('synthetic-a', 1);
      final returned = create('synthetic-a', 1);
      final other = create('synthetic-b', 1);
      final nextLogin = create('synthetic-a', 2);
      addTearDown(() {
        for (final c in [first, returned, other, nextLogin]) {
          c.dispose();
        }
      });
      final preferences = first.read(homeCardPreferenceRepositoryProvider);
      await preferences.save(
        const HomeCardPreferences(order: ['synthetic-card']),
      );
      expect(
        (await returned.read(homeCardPreferenceRepositoryProvider).read())
            .order,
        ['synthetic-card'],
      );
      for (final c in [other, nextLogin]) {
        expect(
          (await c.read(homeCardPreferenceRepositoryProvider).read()).order,
          isEmpty,
        );
      }
      final memory = first.read(memoryRepositoryProvider);
      final original = (await memory.load()).entries.single;
      expect(original.content, contains('MOCK'));
      await memory.apply(
        MemoryAction(
          'UPDATE',
          id: original.id,
          content: 'MOCK 修改后的合成记忆',
          scope: MemoryScope.all,
        ),
      );
      expect(
        (await returned.read(memoryRepositoryProvider).load())
            .entries
            .single
            .content,
        'MOCK 修改后的合成记忆',
      );
      for (final c in [other, nextLogin]) {
        expect(
          (await c.read(memoryRepositoryProvider).load())
              .entries
              .single
              .content,
          original.content,
        );
      }
      await preferences.save(const HomeCardPreferences());
      expect((await preferences.read()).order, isEmpty);
    },
  );
}
