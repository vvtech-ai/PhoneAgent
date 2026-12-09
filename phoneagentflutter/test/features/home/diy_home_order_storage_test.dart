import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/home/data/secure_home_card_preferences.dart';
import 'package:phone_agent/features/home/domain/home_card_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'old preferences migrate and durable intent survives serialization',
    () async {
      final store = SecureHomeCardPreferences([
        'dev',
        'example.test',
        'account-a',
      ]);
      FlutterSecureStorage.setMockInitialValues({
        store.key: jsonEncode({
          'order': ['ordinary', 'diy-skill-existing'],
          'visibility': {'ordinary': false},
        }),
      });
      final old = await store.read();
      expect(old.diyOrderInitialized, isFalse);
      expect(old.order, ['ordinary', 'diy-skill-existing']);
      await store.save(
        old.copy(
          diyOrderInitialized: true,
          diyChange: const DiyHomeChange(
            skillId: 'new',
            cardId: 'diy-skill-new',
            visible: true,
            order: ['diy-skill-new', 'ordinary', 'diy-skill-existing'],
          ),
        ),
      );
      final restored = await store.read();
      expect(restored.diyOrderInitialized, isTrue);
      expect(restored.diyChange!.skillId, 'new');
      expect(restored.diyChange!.visible, isTrue);
      expect(restored.diyChange!.order.first, 'diy-skill-new');
      expect(restored.visibility, old.visibility);
      expect(restored.order, old.order);
    },
  );
}
