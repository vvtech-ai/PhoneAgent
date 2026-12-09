import 'package:flutter/widgets.dart';

import '../../../../core/design/native_notice.dart';
import '../../domain/legal_document_port.dart';

Future<void> openLegalDocument(
  BuildContext context,
  LegalDocumentPort port,
  LegalDocument document,
) async {
  try {
    await port.open(document);
  } catch (_) {
    if (!context.mounted) return;
    showNativeNotice(context, '暂时无法打开协议，请稍后重试');
  }
}
