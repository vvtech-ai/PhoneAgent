import Darwin
import Flutter
import UIKit
import PhoneAgentIdentityCapture
import PhoneAgentTrustedCaller
import PhoneAgentCrashDiagnostics

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private(set) var startupPrivacyAccepted = LocalStorageChannel.startupPrivacyAccepted()
  private var pendingBusinessRegistration: (() -> Void)?
  private var pendingLaunchOptions: [UIApplication.LaunchOptionsKey: Any]?

  func deferStartupNotification(_ payload: [AnyHashable: Any]) {
    pendingLaunchOptions = [.remoteNotification: payload]
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if startupPrivacyAccepted {
      PACrashPlugin.start()
      WatchRecordingChannel.shared.start()
    }
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // Add the process relay after super: an early delegate would make Flutter
    // mark late plugins' launch callbacks as already forwarded.
    if startupPrivacyAccepted {
      TrustedCallerPlugin.startApplicationNotifications(with: self, launchOptions: launchOptions)
    } else if let payload = launchOptions?[.remoteNotification] as? [AnyHashable: Any] {
      deferStartupNotification(payload)
    }
    return launched
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let registry = engineBridge.pluginRegistry
    if let legalRegistrar = registry.registrar(forPlugin: "PhoneAgentLegalDocuments") {
      LegalDocumentChannel.register(with: legalRegistrar)
    }
    // Keep only the URL inbox available so the original entry can be consumed after consent.
    if let inviteRegistrar = registry.registrar(forPlugin: "PhoneAgentInvite") {
      InviteChannel.register(with: inviteRegistrar, canSavePoster: { [weak self] in
        self?.startupPrivacyAccepted == true
      })
    }
    if let privacyRegistrar = registry.registrar(forPlugin: "PhoneAgentStartupPrivacy") {
      FlutterMethodChannel(name: "phone_agent/startup_privacy",
        binaryMessenger: privacyRegistrar.messenger()).setMethodCallHandler { [weak self] call, result in
        guard let self else { result(FlutterMethodNotImplemented); return }
        switch call.method {
        case "accepted":
          // A background launch before first unlock may not be able to read the
          // protected marker. Recheck on the next foreground query.
          if !self.startupPrivacyAccepted, LocalStorageChannel.startupPrivacyAccepted() {
            self.startBusinessAfterConsent()
          }
          result(self.startupPrivacyAccepted)
        case "accept":
          do {
            try self.acceptStartupPrivacy()
            result(nil)
          } catch {
            result(FlutterError(code: "STARTUP_UNAVAILABLE",
              message: "Unable to continue app startup", details: nil))
          }
        case "decline":
          // This action is only exposed by the startup consent gate.
          Darwin.exit(EXIT_SUCCESS)
        default: result(FlutterMethodNotImplemented)
        }
      }
    }
    if startupPrivacyAccepted {
      registerBusinessPlugins(with: registry)
    } else {
      pendingBusinessRegistration = { [weak self] in self?.registerBusinessPlugins(with: registry) }
    }
  }

  private func acceptStartupPrivacy() throws {
    guard !startupPrivacyAccepted else { return }
    try LocalStorageChannel.acceptStartupPrivacy()
    startBusinessAfterConsent()
  }

  private func startBusinessAfterConsent() {
    startupPrivacyAccepted = true
    PACrashPlugin.start()
    WatchRecordingChannel.shared.start()
    let register = pendingBusinessRegistration
    pendingBusinessRegistration = nil
    register?()
    TrustedCallerPlugin.startApplicationNotifications(with: self, launchOptions: pendingLaunchOptions)
    pendingLaunchOptions = nil
  }

  private func registerBusinessPlugins(with registry: FlutterPluginRegistry) {
    if let crashRegistrar = registry.registrar(forPlugin: "PhoneAgentCrashDiagnostics") {
      PACrashPlugin.register(with: crashRegistrar)
    }
    GeneratedPluginRegistrant.register(with: registry)
    if let watchRegistrar = registry.registrar(forPlugin: "PhoneAgentWatchRecording") {
      WatchRecordingChannel.shared.register(with: watchRegistrar)
    }
    if let douRegistrar = registry.registrar(forPlugin: "PhoneAgentDouLayout") {
      DouLayoutChannel.register(with: douRegistrar, host: douRegistrar.viewController)
    }
    if let localRegistrar = registry.registrar(forPlugin: "LocalStorageChannel") {
      LocalStorageChannel.register(with: localRegistrar)
    }
    if let commerceRegistrar = registry.registrar(forPlugin: "PhoneAgentCommercePayment") {
      CommercePaymentChannel.register(with: commerceRegistrar)
    }
    if let recordingRegistrar = registry.registrar(forPlugin: "PhoneAgentCallRecordingPlayer") {
      CallRecordingPlayerChannel.register(with: recordingRegistrar)
    }
    if let trustedRegistrar = registry.registrar(forPlugin: "PhoneAgentTrustedCaller") {
      TrustedCallerPlugin.register(with: trustedRegistrar, settingsGeometryDidChange: { window in
        if let scene = window.windowScene { AppDelegate.refreshDouGeometry(in: scene) }
      })
    }
    if let paragraphRegistrar = registry.registrar(forPlugin: "PhoneAgentNativeParagraph") {
      NativeParagraphChannel.register(with: paragraphRegistrar)
    }
    if let appInfoRegistrar = registry.registrar(forPlugin: "PhoneAgentAppInfo") {
      AppInfoChannel.register(with: appInfoRegistrar)
    }
    if let updateRegistrar = registry.registrar(forPlugin: "PhoneAgentIosUpdate") {
      IosUpdateChannel.register(with: updateRegistrar)
    }
    if let diagnosticRegistrar = registry.registrar(forPlugin: "PhoneAgentDiagnosticDirectory") {
      DiagnosticDirectoryChannel.register(with: diagnosticRegistrar)
    }
    if let callAudioRegistrar = registry.registrar(forPlugin: "PhoneAgentTranslationCallAudio") {
      TranslationCallAudioChannel.register(with: callAudioRegistrar)
    }
    if let outputRegistrar = registry.registrar(forPlugin: "PhoneAgentPcmOutput") {
      PcmOutputChannel.register(with: outputRegistrar)
    }
    if let pcmRegistrar = registry.registrar(forPlugin: "PhoneAgentPcmCapture") {
      PcmCaptureChannel.register(with: pcmRegistrar)
    }
    if let modelRegistrar = registry.registrar(forPlugin: "PhoneAgentDomesticModels") {
      DomesticModelConfigurationChannel.register(with: modelRegistrar)
    }
    if let recordingRegistrar = registry.registrar(forPlugin: "PhoneAgentDomesticRecording") {
      DomesticRecordingChannel.register(with: recordingRegistrar)
    }
    if let sipRouteRegistrar = registry.registrar(forPlugin: "PhoneAgentSipRoute") {
      SipRouteChannel.register(with: sipRouteRegistrar)
    }
    if let clockRegistrar = registry.registrar(forPlugin: "PhoneAgentDeviceClock") {
      DeviceClockChannel.register(with: clockRegistrar)
    }
    if let agentLocationRegistrar = registry.registrar(forPlugin: "PhoneAgentAgentLocation") {
      AgentLocationChannel.register(with: agentLocationRegistrar)
    }
    if let networkRegistrar = registry.registrar(forPlugin: "PhoneAgentNetworkAvailability") {
      NetworkAvailabilityChannel.register(with: networkRegistrar)
    }
    if let contactsRegistrar = registry.registrar(forPlugin: "PhoneAgentContacts") {
      ContactsChannel.register(with: contactsRegistrar)
    }
    if let dialerRegistrar = registry.registrar(forPlugin: "PhoneAgentSystemDialer") {
      SystemDialerChannel.register(with: dialerRegistrar)
    }
    if let permissionRegistrar = registry.registrar(forPlugin: "PhoneAgentPermissions") {
      PermissionChannel.register(with: permissionRegistrar)
    }
    if let locationRegistrar = registry.registrar(forPlugin: "PhoneAgentTranslationLocation") {
      TranslationLocationChannel.register(with: locationRegistrar)
    }
    if let recordingRegistrar = registry.registrar(forPlugin: "PhoneAgentCertifiedRecording") {
      CertifiedRecordingChannel.register(with: recordingRegistrar)
    }
    if let exportRegistrar = registry.registrar(forPlugin: "PhoneAgentRecordingExport") {
      RecordingExportChannel.register(with: exportRegistrar)
    }
    if let taskFileRegistrar = registry.registrar(forPlugin: "PhoneAgentTaskFiles") {
      TaskFileChannel.register(with: taskFileRegistrar)
    }
    if let identityRegistrar = registry.registrar(forPlugin: "PhoneAgentIdentityCapture") {
      IdentityCapturePlugin.register(with: identityRegistrar, presentationRestorer: { window in
        (window.windowScene?.delegate as? SceneDelegate)?.identityCaptureRestoration(for: window)
      })
    }
    TrustedCallerPlugin.installNotificationRelay()
    if #available(iOS 16.1, *) {
      TrustedCallerPlugin.setActivityReportObserver { report in
        DispatchQueue.main.async {
          TrustedIdentityActivityManager.shared.receive(report as? [String: Any])
        }
      }
    }
  }

  static func refreshDouGeometry(in scene: UIWindowScene) {
    guard DouDeviceQualification.supported else { return }
    if let presented = scene.keyWindow?.rootViewController?.presentedViewController,
       TrustedCallerPlugin.isSettingsPresentation(presented) {
      presented.setNeedsUpdateOfSupportedInterfaceOrientations()
    } else {
      DouDisplayPolicy.update(scene)
      (scene.delegate as? SceneDelegate)?.updateDisplayTransition(in: scene)
    }
  }

  override func application(
    _ application: UIApplication,
    supportedInterfaceOrientationsFor window: UIWindow?
  ) -> UIInterfaceOrientationMask {
    // Declaration alone never unlocks other iPhones, iPads or unknown hardware.
    guard DouDeviceQualification.supported else { return .portrait }
    var controller = window?.rootViewController
    var presentsTrustedCallerSettings = false
    while let presented = controller?.presentedViewController {
      presentsTrustedCallerSettings = presentsTrustedCallerSettings ||
        TrustedCallerPlugin.isSettingsPresentation(presented)
      controller = presented
    }
    guard controller is FlutterViewController || LegalDocumentChannel.isDocumentBrowser(controller)
      || presentsTrustedCallerSettings else { return .portrait }
    if controller is FlutterViewController { return [.portrait, .landscapeLeft, .landscapeRight] }
    return DouDisplayPolicy.orientations(for: window)
  }

  override func application(
    _ app: UIApplication, open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if startupPrivacyAccepted && TrustedCallerPlugin.handleTrustedIdentityURL(url) { return true }
    return super.application(app, open: url, options: options)
  }
}
