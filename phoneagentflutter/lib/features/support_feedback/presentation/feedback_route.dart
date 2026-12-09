import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/business_providers.dart';
import '../../../app/support_feedback_providers.dart';
import '../../auth/presentation/controller/auth_providers.dart';
import '../../auth/presentation/controller/session_controller.dart';
import 'feedback_page.dart';

class FeedbackRoute extends ConsumerWidget {
  const FeedbackRoute({super.key}) : guest = false;
  const FeedbackRoute.guest({super.key}) : guest = true;

  final bool guest;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (guest) {
      final signedOut = sessionControllerProvider.select(
        (state) => state.phase == SessionPhase.signedOut,
      );
      final route = ModalRoute.of(context);
      ref.listen(signedOut, (_, next) {
        if (next || route == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (route.isActive) route.navigator?.removeRoute(route);
        });
      });
      if (!ref.watch(signedOut)) return const SizedBox.shrink();
    }
    final epoch = guest ? null : ref.watch(loginEpochProvider);
    final provider = guest
        ? guestSupportFeedbackProvider
        : supportFeedbackProvider;
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    bool current() =>
        context.mounted &&
        ModalRoute.of(context)?.isCurrent == true &&
        identical(controller, ref.read(provider.notifier));
    return FeedbackPage(
      key: ValueKey(epoch),
      state: state,
      onDescription: (value) {
        if (current()) controller.edit(description: value);
      },
      onContact: (value) {
        if (current()) controller.edit(contact: value);
      },
      onLogs: (value) {
        if (current()) controller.edit(includeLogs: value);
      },
      onAdd: () {
        if (current()) {
          controller.addImages(ref.read(feedbackImagePickerProvider).pick);
        }
      },
      onRemove: (index) {
        if (current()) controller.removeImage(index);
      },
      onSubmit: () {
        if (current()) controller.submit();
      },
    );
  }
}
