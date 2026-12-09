import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/translation/domain/translation_call_view.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_transcript_thread.dart';

void main() {
  final records = List.generate(
    20,
    (i) => TranslationTranscript(
      id: '$i',
      leg: 'local',
      source: '示例$i',
      translated: 'sample $i',
    ),
  );

  testWidgets('reverse thread respects caller coverage insets', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 200,
            child: TranslationTranscriptThread(
              transcripts: records,
              contentPadding: const EdgeInsets.only(top: 24, bottom: 32),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final thread = tester.getRect(find.byType(TranslationTranscriptThread));
    expect(
      tester.getBottomRight(find.byKey(const ValueKey('local:19'))).dy,
      lessThanOrEqualTo(thread.bottom - 32),
    );
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(position.pixels, 0);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('local:0'))).dy,
      greaterThanOrEqualTo(thread.top + 24),
    );
  });

  testWidgets('compact scrolling header is not alpha masked', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 150,
            child: TranslationTranscriptThread(
              transcripts: records,
              header: const Text('姓名与计时'),
            ),
          ),
        ),
      ),
    );
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('姓名与计时'), findsOneWidget);
    expect(
      find.ancestor(of: find.text('姓名与计时'), matching: find.byType(ShaderMask)),
      findsNothing,
    );
  });
}
