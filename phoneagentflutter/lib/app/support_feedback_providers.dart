import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/diagnostics/diagnostic_event.dart';
import '../core/network/account_session.dart';
import '../features/app_logs/data/zip_log_repository.dart';
import '../features/app_logs/domain/format_device_environment.dart';
import '../features/auth/presentation/controller/auth_providers.dart';
import '../features/auth/presentation/controller/session_controller.dart';
import '../features/support_feedback/data/api_feedback_gateway.dart';
import '../features/support_feedback/data/feedback_image_picker.dart';
import '../features/support_feedback/data/feedback_image_processor.dart';
import '../features/support_feedback/data/guest_feedback_api.dart';
import '../features/support_feedback/presentation/feedback_controller.dart';
import '../features/support_feedback/presentation/feedback_state.dart';
import 'app_providers.dart';
import 'business_providers.dart';
import 'diagnostics_providers.dart';
import 'log_report_providers.dart';
import 'request_signing_providers.dart';

final feedbackImagePickerProvider = Provider(
  (_) => FeedbackImagePicker(ImagePicker(), FeedbackImageProcessor()),
);

final supportFeedbackProvider =
    StateNotifierProvider.autoDispose<FeedbackController, FeedbackState>((ref) {
      ref.watch(loginEpochProvider);
      final session = ref.read(sessionControllerProvider.notifier);
      final owner = session.credentials;
      if (owner == null) throw ApiFailure.signedOut;
      final environment = ref.watch(deviceEnvironmentSourceProvider);
      return FeedbackController(
        gateway: ApiFeedbackGateway(ref.watch(accountApiProvider)),
        logs: ref.watch(logReportRepositoryProvider),
        current: () => owner.sameLogin(session.credentials),
        deviceInfo: () async {
          final metadata = await environment.read();
          if (!owner.sameLogin(session.credentials)) {
            throw ApiFailure.sessionChanged;
          }
          return formatDeviceEnvironment(metadata);
        },
      );
    });

final guestSupportFeedbackProvider =
    StateNotifierProvider.autoDispose<FeedbackController, FeedbackState>((ref) {
      final session = ref.read(sessionControllerProvider.notifier);
      if (!session.isSignedOut) throw ApiFailure.sessionChanged;
      var valid = true;
      bool current() => valid && session.mounted && session.isSignedOut;

      final transport = GuestFeedbackApi(
        ref.watch(appConfigProvider),
        signing: ref.watch(requestSigningProvider),
        current: current,
      );
      void revoke() {
        valid = false;
        transport.close();
      }

      ref.onDispose(revoke);
      ref.listen(sessionControllerProvider.select((state) => state.phase), (
        _,
        phase,
      ) {
        if (phase != SessionPhase.signedOut) revoke();
      });

      // Capture the signed-out namespace once. A login cannot redirect this
      // controller's preparation or acknowledgement to an account journal.
      final scope = ref.read(diagnosticStorageScopeProvider);
      final journal = ref.watch(diagnosticJournalByScopeProvider(scope));
      final environment = ref.watch(deviceEnvironmentSourceProvider);
      final logs = ZipLogRepository(
        journal,
        readEnvironment: environment.read,
        uploadBundle: (_) => throw UnsupportedError('Guest feedback only'),
        excludeOperations: const {
          DiagnosticOperation.androidMainUnhandled,
          DiagnosticOperation.androidBackgroundUnhandled,
          DiagnosticOperation.iosNativeCrash,
          DiagnosticOperation.iosIdentityTrace,
        },
      );
      return FeedbackController(
        gateway: ApiFeedbackGateway.guest(transport),
        logs: logs,
        current: current,
        deviceInfo: () async {
          final metadata = await environment.read();
          if (!current()) throw ApiFailure.sessionChanged;
          return formatDeviceEnvironment(metadata);
        },
      );
    });
