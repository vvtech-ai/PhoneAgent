import 'package:flutter/material.dart';

import '../../../../core/design/safe_bottom_list_view.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/native_detail_header.dart';
import '../../../../core/design/native_page_header.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/dou/dou_page_layout.dart';
import '../../../../app/translation_access_providers.dart';
import '../controller/translation_setup_controller.dart';
import '../widgets/translation_access_message.dart';
import '../widgets/translation_catalog_status.dart';
import 'translation_selection_pages.dart';

class TranslationSettingsRoute extends ConsumerWidget {
  const TranslationSettingsRoute({super.key, required this.controller});
  final TranslationSetupController controller;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(translationAccessProvider);
    if (!access.showOverseasSettings) {
      void back() {
        if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context);
        }
      }

      return Scaffold(
        backgroundColor: const Color(0xFFFBFCFD),
        body: DouPageLayout(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                if (DouLayoutScope.dataOf(context).enabled)
                  NativePageHeader(title: '海外实时翻译', onBack: back)
                else
                  NativeDetailHeader(title: '海外实时翻译', onBack: back),
                Expanded(
                  child: SafeBottomListView(
                    padding: const EdgeInsets.all(20),
                    children: [Text(translationAccessMessage(access))],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return TranslationSettingsPage(
      controller: controller,
      canEdit: () =>
          context.mounted &&
          ref.read(translationAccessProvider).showOverseasSettings,
      serviceStatusBuilder: (region) =>
          TranslationCatalogStatus(region: region),
    );
  }
}
