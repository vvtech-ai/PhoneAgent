import Flutter
import UIKit

/// UI lifecycle belongs to the single scene; process/APNs work remains in AppDelegate.
class SceneDelegate: FlutterSceneDelegate {
  private var geometrySyncScheduled = false
  private var lastDisplayRole: String?
  private let identityOrientation = DouLandscapeRestorer()
  private var nativeKeyboardDismissal: NativeKeyboardDismissal?

  private var unfoldPending = false
  private var unfoldAttempts = 0
  private var retry: DispatchWorkItem?

  private func observeDisplay(in scene: UIWindowScene) {
    guard DouDeviceQualification.supported else { return }
    let role = DouDisplayPolicy.role(nativeSize: scene.screen.nativeBounds.size)
    guard role != "unknown", role != lastDisplayRole else { return }
    retry?.cancel()
    retry = nil
    unfoldPending = lastDisplayRole == "outer" && role == "inner"
    unfoldAttempts = 0
    lastDisplayRole = role
  }

  func updateDisplayTransition(in scene: UIWindowScene) {
    observeDisplay(in: scene)
    guard unfoldPending, scene.activationState == .foregroundActive,
          let window = scene.keyWindow ?? self.window, window.windowScene === scene,
          let host = window.rootViewController as? FlutterViewController,
          host.presentedViewController == nil else { return }
    if scene.interfaceOrientation.isLandscape && window.bounds.width > window.bounds.height {
      unfoldPending = false
      retry?.cancel()
      retry = nil
      return
    }
    guard retry == nil, unfoldAttempts < 4 else { return }
    unfoldAttempts += 1
    let work = DispatchWorkItem { [weak self, weak scene] in
      guard let self, let scene else { return }
      self.retry = nil
      if self.unfoldAttempts >= 4 { self.unfoldPending = false }
      self.updateDisplayTransition(in: scene)
    }
    retry = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 * Double(unfoldAttempts), execute: work)
    host.setNeedsUpdateOfSupportedInterfaceOrientations()
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape)) { error in
      NSLog("DuoGeometry unfold request deferred: %@", error.localizedDescription)
    }
  }

  func identityCaptureRestoration(for window: UIWindow) -> (() -> Void)? {
    identityOrientation.restoration(for: window)
  }

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    if let app = UIApplication.shared.delegate as? AppDelegate, !app.startupPrivacyAccepted,
       let payload = connectionOptions.notificationResponse?.notification.request.content.userInfo {
      app.deferStartupNotification(payload)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let windowScene = scene as? UIWindowScene {
      nativeKeyboardDismissal = NativeKeyboardDismissal(scene: windowScene)
      observeDisplay(in: windowScene)
      DouDisplayPolicy.update(windowScene)
    }
  }

  @available(iOS 27.0, *)
  override func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
    // This is the scene capability declaration used during display migration,
    // before the window and its root controller have moved to the new display.
    guard DouDeviceQualification.supported else { return .portrait }
    return [.portrait, .landscapeLeft, .landscapeRight]
  }

  @available(iOS 26.0, *)
  override func windowScene(_ windowScene: UIWindowScene,
                   didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry) {
    observeDisplay(in: windowScene)
    guard DouDeviceQualification.supported, !geometrySyncScheduled,
          !windowScene.effectiveGeometry.isInteractivelyResizing else { return }
    geometrySyncScheduled = true
    DispatchQueue.main.async { [weak self, weak windowScene] in
      guard let self else { return }
      self.geometrySyncScheduled = false
      guard let scene = windowScene, scene.activationState == .foregroundActive,
            let window = scene.keyWindow ?? self.window, window.windowScene === scene,
            let view = window.rootViewController?.viewIfLoaded else { return }
      window.setNeedsLayout()
      view.setNeedsLayout()
      window.layoutIfNeeded()
      view.layoutIfNeeded()
      AppDelegate.refreshDouGeometry(in: scene)
    }
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    if let windowScene = scene as? UIWindowScene {
      AppDelegate.refreshDouGeometry(in: windowScene)
      identityOrientation.restoreIfReady(in: windowScene)
    }
    if (UIApplication.shared.delegate as? AppDelegate)?.startupPrivacyAccepted == true {
      TrustedIdentityActivityManager.shared.resume()
    }
  }

}

/// Third-party UIKit forms are outside the Flutter gesture tree. Observe native
/// editing only in this scene and leave controls and scrolling to their owners.
private final class NativeKeyboardDismissal: NSObject, UIGestureRecognizerDelegate {
  private weak var scene: UIWindowScene?
  private weak var editor: UIView?
  private var gestures: [UIGestureRecognizer] = []

  init(scene: UIWindowScene) {
    self.scene = scene
    super.init()
    let center = NotificationCenter.default
    for name in [UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification] {
      center.addObserver(self, selector: #selector(began(_:)), name: name, object: nil)
    }
    for name in [UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification] {
      center.addObserver(self, selector: #selector(ended(_:)), name: name, object: nil)
    }
  }

  @objc private func began(_ note: Notification) {
    guard let field = note.object as? UIView, let window = field.window,
          window.windowScene === scene else { return }
    detach()
    editor = field
    gestures = [UITapGestureRecognizer(target: self, action: #selector(dismiss))]
    for direction in [UISwipeGestureRecognizer.Direction.up, .down] {
      let swipe = UISwipeGestureRecognizer(target: self, action: #selector(dismiss))
      swipe.direction = direction
      gestures.append(swipe)
    }
    for gesture in gestures {
      gesture.delegate = self
      gesture.cancelsTouchesInView = false
      gesture.delaysTouchesEnded = false
      window.addGestureRecognizer(gesture)
    }
  }

  func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    guard let editor, editor.isFirstResponder, editor.window === touch.window else { return false }
    var candidate = touch.view
    while let view = candidate, view !== touch.window {
      if view is UIControl || view is UITextView || view is UITableViewCell ||
          view is UICollectionViewCell || view.accessibilityTraits.contains(.button) { return false }
      if view.next is UIViewController { break }
      if let scroll = view as? UIScrollView {
        let contentHeight = scroll.contentSize.height + scroll.adjustedContentInset.top + scroll.adjustedContentInset.bottom
        if gesture is UISwipeGestureRecognizer && scroll.isScrollEnabled &&
            (contentHeight > scroll.bounds.height || scroll.refreshControl != nil) { return false }
      } else if view.gestureRecognizers?.contains(where: { $0.isEnabled }) == true {
        return false
      }
      candidate = view.superview
    }
    return true
  }

  @objc private func dismiss() { editor?.resignFirstResponder() }
  @objc private func ended(_ note: Notification) {
    if let field = note.object as? UIView, field === editor { detach() }
  }
  private func detach() {
    for gesture in gestures { gesture.view?.removeGestureRecognizer(gesture) }
    gestures.removeAll()
    editor = nil
  }
  deinit {
    NotificationCenter.default.removeObserver(self)
    detach()
  }
}
