import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dou_resize_cycle.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:phone_agent/features/contacts/domain/contact_records.dart';
import 'package:phone_agent/features/contacts/presentation/controller/contacts_controller.dart';
import 'package:phone_agent/features/contacts/presentation/pages/contact_detail_page.dart';

void main() {
  for (final size in [
    const Size(430, 626),
    const Size(960, 675),
    const Size(720, 960),
    const Size(680, 430),
  ]) {
    testWidgets(
      'DOU contact $size keeps one original dial action and busy guard',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var calls = 0, tasks = 0;
        Widget page(bool busy) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: DouLayoutScope(
              data: const DouLayoutData(enabled: true),
              child: child!,
            ),
          ),
          home: Scaffold(
            body: NativePageBackground(
              child: ContactDetailPage(
                state: const ContactsState(
                  selected: ContactRecord(
                    name: '测试联系人',
                    phone: '+12025550101',
                    systemDialPhone: '+1 (202) 555-0101',
                  ),
                ),
                onBack: () {},
                onEdit: () {},
                onRetry: () {},
                onCall: () => calls++,
                onTask: () => tasks++,
                dialBusy: busy,
              ),
            ),
          ),
        );
        await tester.pumpWidget(page(false));
        await tester.pumpAndSettle();
        await douResizeCycle(
          tester,
          target: find.byKey(const ValueKey('contact-detail-call')),
          label: 'contact-detail',
        );
        expect(
          find.byKey(const ValueKey('contact-detail-call')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('contact-detail-task')),
          findsOneWidget,
        );
        final side = size.width < 600 || size.width > size.height;
        expect(find.text(side ? '拨号' : '拨打电话'), findsOneWidget);
        expect(find.text(side ? '新任务' : '发起任务'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const ValueKey('contact-detail-call')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('contact-detail-call')));
        expect(calls, 1);
        await tester.ensureVisible(
          find.byKey(const ValueKey('contact-detail-task')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('contact-detail-task')));
        expect(tasks, 1);
        await tester.pumpWidget(page(true));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('contact-detail-call')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('contact-detail-call')));
        expect(calls, 1);
        expect(find.text('备注'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
