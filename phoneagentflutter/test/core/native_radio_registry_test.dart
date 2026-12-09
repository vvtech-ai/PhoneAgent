import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/native_radio_registry.dart';

void main() {
  testWidgets(
    'registry preserves selection and a single per-control callback',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        var callbacks = 0;
        bool? selected = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => Radio<bool>(
                  value: true,
                  groupRegistry: NativeRadioRegistry<bool>(
                    groupValue: selected,
                    onChanged: (value) => setState(() {
                      selected = value;
                      callbacks++;
                    }),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(RadioGroup<bool>), findsNothing);
        final radio = find.byType(Radio<bool>);
        await tester.tap(radio);
        await tester.pump();
        expect(selected, isTrue);
        expect(callbacks, 1);
        expect(
          tester.getSemantics(radio).flagsCollection.isChecked,
          CheckedState.isTrue,
        );
        await tester.tap(radio);
        await tester.pump();
        expect(
          callbacks,
          1,
          reason: 'selected non-toggleable radio remains selected',
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'explicit disabled state suppresses callback and exposes disabled',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        var callbacks = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Radio<bool>(
                value: true,
                enabled: false,
                groupRegistry: NativeRadioRegistry<bool>(
                  groupValue: null,
                  onChanged: (_) => callbacks++,
                ),
              ),
            ),
          ),
        );
        final radio = find.byType(Radio<bool>);
        expect(
          tester.getSemantics(radio).flagsCollection.isEnabled,
          Tristate.isFalse,
        );
        await tester.tap(radio);
        await tester.pump();
        expect(callbacks, 0);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );
}
