import Flutter
import UIKit
import Darwin

/// Independent Apple iPhoneOS device_traits.db maps v68ap/iPhone19,4 to
/// "iPhone Duo". Simulator mapping is separately verified in its device profile.
enum DouDeviceQualification {
  private static let knownOrdinaryModels: Set<String> = ["iPhone19,2", "iPhone19,3", "iPhone19,7"]

  static var model: String? {
    #if targetEnvironment(simulator)
    return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]
    #else
    var length = 0
    guard sysctlbyname("hw.machine", nil, &length, nil, 0) == 0,
      length > 1, length <= 256 else { return nil }
    var buffer = [CChar](repeating: 0, count: length)
    guard sysctlbyname("hw.machine", &buffer, &length, nil, 0) == 0 else { return nil }
    return String(cString: buffer)
    #endif
  }

  static var state: String {
    guard #available(iOS 27.1, *) else { return "unsupported" }
    return classify(model)
  }

  static func classify(_ model: String?) -> String {
    guard let model else { return "unknown" }
    if model == "iPhone19,4" { return "supported" }
    return knownOrdinaryModels.contains(model) ? "unsupported" : "unknown"
  }

  static var supported: Bool {
    state == "supported"
  }

  static var evidence: String {
    if supported {
      #if targetEnvironment(simulator)
      return "appleSimulatorProfile:iPhone19,4"
      #else
      return "appleIOSDeviceTraits:iPhone19,4"
      #endif
    }
    if state == "unsupported" { return "unsupportedOSOrVerifiedOrdinaryModel" }
    return "unverifiedDevice"
  }
}

/// Display classification runs only after exact device qualification. These are
/// Apple's physical display modes (device profile), never app/window sizes.
enum DouDisplayPolicy {
  static func role(nativeSize: CGSize) -> String {
    let short = min(nativeSize.width, nativeSize.height)
    let long = max(nativeSize.width, nativeSize.height)
    if short == 1398 && long == 2034 { return "outer" }
    // Simulator display mode and the physical Duo panel respectively.
    if (short == 2007 && long == 2853) || (short == 1878 && long == 2670) { return "inner" }
    return "unknown"
  }

  static func role(for window: UIWindow?) -> String {
    guard DouDeviceQualification.supported,
      let screen = window?.windowScene?.screen else { return "unknown" }
    return role(nativeSize: screen.nativeBounds.size)
  }

  static func orientations(for window: UIWindow?) -> UIInterfaceOrientationMask {
    role(for: window) == "inner" ? [.portrait, .landscapeLeft, .landscapeRight] : .portrait
  }

  static func update(_ scene: UIWindowScene) {
    guard DouDeviceQualification.supported, let window = scene.keyWindow,
      let host = window.rootViewController, host.presentedViewController == nil else { return }
    if #available(iOS 16.0, *) {
      host.setNeedsUpdateOfSupportedInterfaceOrientations()
      if role(for: window) == "outer", scene.interfaceOrientation != .portrait {
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in
          // The system can defer during an active transition. The next native
          // geometry notification re-evaluates the same policy; no retry loop.
        }
      }
    }
  }
}

/// Physical sides in the oriented screen coordinate space, independent of text direction.
enum DouRailPlacement {
  static func halfWindowEdge(_ frame: CGRect, in screen: CGRect) -> String? {
    guard screen.width > screen.height, frame.width > 0, frame.height > 0,
          frame.width <= screen.width * 0.62, frame.height >= screen.height * 0.65 else { return nil }
    if frame.midX < screen.minX + screen.width * 0.35 { return "leading" }
    if frame.midX > screen.minX + screen.width * 0.65 { return "trailing" }
    return nil
  }

  static func upperOverlayEdge(_ rect: CGRect, in view: CGRect) -> String? {
    guard rect.width > 0, rect.width < view.width / 2, rect.height > 0,
          rect.midY < view.midY else { return nil }
    if rect.midX < view.minX + view.width * 0.25 { return "leading" }
    if rect.midX > view.maxX - view.width * 0.25 { return "trailing" }
    return nil
  }
}

/// Restores a qualified inner window after a portrait-only modal closes.
final class DouLandscapeRestorer {
  private weak var pendingWindow: UIWindow?
  private var pendingOrientation: UIInterfaceOrientationMask?

  func restoration(for window: UIWindow) -> (() -> Void)? {
    guard DouDisplayPolicy.role(for: window) == "inner",
      let scene = window.windowScene else { return nil }
    let orientation: UIInterfaceOrientationMask
    switch scene.interfaceOrientation {
    case .landscapeLeft: orientation = .landscapeLeft
    case .landscapeRight: orientation = .landscapeRight
    default: return nil
    }
    return { [weak self, weak window, weak scene] in
      guard let self, let window, let scene, window.windowScene === scene else { return }
      self.pendingWindow = window
      self.pendingOrientation = orientation
      DispatchQueue.main.async { [weak self, weak scene] in
        if let scene { self?.restoreIfReady(in: scene) }
      }
    }
  }

  func restoreIfReady(in scene: UIWindowScene) {
    guard let orientation = pendingOrientation,
      scene.activationState == .foregroundActive else { return }
    let window = pendingWindow
    pendingOrientation = nil
    pendingWindow = nil
    guard let window, window.windowScene === scene,
      DouDisplayPolicy.role(for: window) == "inner",
      let host = window.rootViewController as? FlutterViewController,
      host.presentedViewController == nil else { return }
    host.setNeedsUpdateOfSupportedInterfaceOrientations()
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientation))
  }
}

/// Read-only view geometry. No account, SDK, audio or task state is owned here.
final class DouLayoutChannel: NSObject, FlutterPlugin {
  private weak var host: FlutterViewController?
  private var registrar: FlutterPluginRegistrar?
  private let channel: FlutterMethodChannel
  private let readReduceTransparency: () -> Bool
  private var observer: DouRegionObserver?
  private var transparencyObserver: NSObjectProtocol?
  private var sceneObserver: NSObjectProtocol?
  private var watching = false
  private var scheduled = false
  private var revision: Int64 = 0
  private var previous: NSDictionary?
  private var lastSnapshot: [String: Any] = [:]

  init(messenger: FlutterBinaryMessenger, host: FlutterViewController?,
       readReduceTransparency: @escaping () -> Bool = { UIAccessibility.isReduceTransparencyEnabled }) {
    self.host = host
    self.readReduceTransparency = readReduceTransparency
    channel = FlutterMethodChannel(name: "phone_agent/dou_layout", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      self.handle(call, result: result)
    }
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    register(with: registrar, host: nil)
  }

  static func register(with registrar: FlutterPluginRegistrar, host: UIViewController?) {
    let plugin = DouLayoutChannel(messenger: registrar.messenger(), host: host as? FlutterViewController)
    plugin.registrar = registrar
    registrar.publish(plugin)
  }

  private var currentHost: FlutterViewController? {
    if let host { return host }
    if let controller = registrar?.viewController as? FlutterViewController { return controller }
    // The implicit engine can be registered before UIKit attaches the scene.
    return UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first(where: { $0.activationState != .unattached && $0.activationState != .background })?
      .keyWindow?.rootViewController as? FlutterViewController
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "read": result(snapshot())
    case "watch":
      watching = true
      if sceneObserver == nil {
        sceneObserver = NotificationCenter.default.addObserver(
          forName: UIScene.didActivateNotification, object: nil, queue: .main
        ) { [weak self] _ in
          self?.attachObserver()
          self?.scheduleSnapshot()
        }
      }
      attachObserver()
      if transparencyObserver == nil, DouDeviceQualification.supported {
        transparencyObserver = NotificationCenter.default.addObserver(
          forName: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
          object: nil, queue: .main
        ) { [weak self] _ in self?.scheduleSnapshot() }
      }
      result(snapshot())
    case "unwatch":
      watching = false
      observer?.removeFromSuperview()
      observer = nil
      stopSceneWatch()
      stopTransparencyWatch()
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func attachObserver() {
    guard observer == nil, DouDeviceQualification.supported, let view = currentHost?.view else { return }
    let observer = DouRegionObserver(frame: view.bounds)
    observer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    observer.isUserInteractionEnabled = false
    observer.isAccessibilityElement = false
    observer.accessibilityElementsHidden = true
    observer.backgroundColor = .clear
    observer.changed = { [weak self] in self?.scheduleSnapshot() }
    self.observer = observer
    view.addSubview(observer)
    observer.setNeedsUpdateConstraints()
  }

  private func scheduleSnapshot() {
    guard watching, !scheduled else { return }
    scheduled = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.scheduled = false
      guard self.watching else { return }
      let oldRevision = self.revision
      let value = self.snapshot()
      if self.revision != oldRevision { self.channel.invokeMethod("changed", arguments: value) }
    }
  }

  private func snapshot() -> [String: Any] {
    if watching && observer == nil { attachObserver() }
    let view = currentHost?.viewIfLoaded
    let supported = DouDeviceQualification.supported
    var value: [String: Any] = [
      "qualification": DouDeviceQualification.state,
      "evidence": DouDeviceQualification.evidence,
      "viewId": view.map { String(describing: ObjectIdentifier($0)) } ?? "",
      "sceneId": view?.window?.windowScene?.session.persistentIdentifier ?? "",
      "viewWidth": view?.bounds.width ?? 0,
      "viewHeight": view?.bounds.height ?? 0,
      "scale": view?.window?.screen.scale ?? 1,
      "barEdge": "unspecified",
      "regions": [[String: Any]](),
      "reduceTransparency": readReduceTransparency(),
      "displayRole": DouDisplayPolicy.role(for: view?.window),
    ]
    if let view {
      let safe = view.safeAreaInsets
      value["safeArea"] = ["left": safe.left, "top": safe.top, "right": safe.right, "bottom": safe.bottom]
      if supported, #available(iOS 27.1, *) {
        switch view.traitCollection.verticalBarEdge {
        case .leading: value["barEdge"] = "leading"
        case .trailing: value["barEdge"] = "trailing"
        default: break
        }
        // Query in updateConstraints for automatic reserved-region invalidation.
        // Convert from the observer to this Flutter view; frame includes margins.
        if let observer {
          var regions = observer.regions.map { region in
            let rect = observer.convert(region.frame, to: view)
              .offsetBy(dx: -view.bounds.minX, dy: -view.bounds.minY)
            return ["id": region.id, "kind": region.kind,
                    "x": rect.minX, "y": rect.minY, "width": rect.width, "height": rect.height] as [String: Any]
          }
          let edges = Set(observer.regions.compactMap { region -> String? in
            guard region.kind == "occlusion" else { return nil }
            return DouRailPlacement.upperOverlayEdge(observer.convert(region.frame, to: view), in: view.bounds)
          })
          if edges.count == 1 { value["barEdge"] = edges.first }
          let status = observer.statusFrame
          if !status.isEmpty {
            let rect = observer.convert(status, to: view).offsetBy(dx: -view.bounds.minX, dy: -view.bounds.minY)
            if let edge = DouRailPlacement.upperOverlayEdge(rect, in: view.bounds) {
              value["barEdge"] = edge
            }
            regions.append(["id": "scene-status-bar", "kind": "occlusion",
                            "x": rect.minX, "y": rect.minY, "width": rect.width, "height": rect.height])
          }
          if let scene = view.window?.windowScene, DouDisplayPolicy.role(for: view.window) == "inner" {
            let space = scene.screen.coordinateSpace
            let frame = view.convert(view.bounds, to: space)
            if let edge = DouRailPlacement.halfWindowEdge(frame, in: space.bounds) {
              value["barEdge"] = edge
            }
          }
          value["regions"] = regions
        }
      }
    }
    let comparison = value as NSDictionary
    if previous == nil || !comparison.isEqual(previous!) {
      revision += 1
      previous = comparison
      value["revision"] = revision
      lastSnapshot = value
    }
    return lastSnapshot
  }

  func detachFromEngine(for registrar: FlutterPluginRegistrar) { close() }

  func close() {
    watching = false
    registrar = nil
    observer?.removeFromSuperview()
    observer = nil
    stopSceneWatch()
    stopTransparencyWatch()
    channel.setMethodCallHandler(nil)
  }

  private func stopTransparencyWatch() {
    if let transparencyObserver {
      NotificationCenter.default.removeObserver(transparencyObserver)
      self.transparencyObserver = nil
    }
  }

  private func stopSceneWatch() {
    if let sceneObserver {
      NotificationCenter.default.removeObserver(sceneObserver)
      self.sceneObserver = nil
    }
  }

  deinit { close() }
}

/// Transparent geometry observer; never intercepts touch or adds safe-area space.
private final class DouRegionObserver: UIView {
  struct Region {
    let id: String
    let kind: String
    let frame: CGRect
  }
  var changed: (() -> Void)?
  private(set) var regions: [Region] = []
  private var lastBounds: CGRect = .null
  private var identityMap: AnyObject?
  private var statusTimer: Timer?
  private var previousStatusFrame = CGRect.zero
  private var previousScreenFrame = CGRect.null
  private var previousOcclusions: [CGRect] = []

  var statusFrame: CGRect {
    guard let scene = window?.windowScene, let manager = scene.statusBarManager,
          !manager.isStatusBarHidden, !manager.statusBarFrame.isEmpty else { return .zero }
    let frame = convert(manager.statusBarFrame, from: scene.coordinateSpace).intersection(bounds)
    return frame.isNull ? .zero : frame
  }

  // System overlays can move without any change to Flutter's view bounds.
  private func updateStatusFrame() {
    guard window?.windowScene?.activationState == .foregroundActive else { return }
    let frame = statusFrame
    if let space = window?.windowScene?.screen.coordinateSpace {
      let screenFrame = convert(bounds, to: space)
      if screenFrame != previousScreenFrame {
        previousScreenFrame = screenFrame
        changed?()
      }
    }
    if #available(iOS 27.1, *) {
      let occlusions = reservedRegions(kind: .occlusion).filter(\.isActive).map(\.frame)
      if occlusions != previousOcclusions {
        previousOcclusions = occlusions
        setNeedsUpdateConstraints()
      }
    }
    if frame != previousStatusFrame {
      previousStatusFrame = frame
      changed?()
    }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    if #available(iOS 27.1, *) {
      registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
        (view: DouRegionObserver, _: UITraitCollection) in view.changed?()
      }
    }
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func updateConstraints() {
    if #available(iOS 27.1, *) {
      let identities = (identityMap as? DouRegionIdentityMap) ?? DouRegionIdentityMap()
      identityMap = identities
      let all = reservedRegions(kind: .occlusion, options: .includeInactive)
        + reservedRegions(kind: .division, options: .includeInactive)
      identities.retain(all.map(\.id))
      regions = all.filter(\.isActive)
        .map { Region(id: identities.identifier($0.id), kind: $0.kind == .division ? "division" : "occlusion", frame: $0.frame) }
        .sorted { ($0.kind + $0.id) < ($1.kind + $1.id) }
    }
    super.updateConstraints()
    changed?()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if bounds != lastBounds {
      lastBounds = bounds
      setNeedsUpdateConstraints()
      changed?()
    }
  }

  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    changed?()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    statusTimer?.invalidate()
    statusTimer = nil
    if window != nil {
      let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.updateStatusFrame() }
      RunLoop.main.add(timer, forMode: .common)
      statusTimer = timer
    }
    setNeedsUpdateConstraints()
    changed?()
  }

  deinit { statusTimer?.invalidate() }

  override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    super.traitCollectionDidChange(previousTraitCollection)
    changed?()
  }
}

/// IDs are opaque: their public description can be identical for distinct IDs.
@available(iOS 27.1, *)
private final class DouRegionIdentityMap {
  private var identifiers: [UIView.ReservedRegion.ID: String] = [:]
  private var next: UInt64 = 0

  func identifier(_ id: UIView.ReservedRegion.ID) -> String {
    if let value = identifiers[id] { return value }
    next += 1
    let value = "region-\(next)"
    identifiers[id] = value
    return value
  }

  func retain(_ ids: [UIView.ReservedRegion.ID]) {
    // A temporarily non-overlapping region keeps its identity when it returns.
    // Bound retained OS identifiers without allocating on every pose change.
    guard identifiers.count > 64 else { return }
    let current = Set(ids)
    identifiers = identifiers.filter { current.contains($0.key) }
  }
}

/// Restrict the presenting Flutter controller to its current panel, independently
/// of the orientations its window scene can negotiate on the next display.
@objc(PhoneAgentMainFlutterViewController)
final class PhoneAgentMainFlutterViewController: FlutterViewController {
  override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
    guard DouDeviceQualification.supported else { return .portrait }
    // UIKit asks before the view moves. Answering with the old outer panel's
    // portrait mask can put the whole scene into a portrait compatibility window.
    return [.portrait, .landscapeLeft, .landscapeRight]
  }
}

/// The trusted identity display engine is explicit and bypasses AppDelegate's
/// implicit-engine registration. It uses this controller by runtime class name.
@objc(PhoneAgentDouFlutterViewController)
final class DouFlutterViewController: FlutterViewController {
  private var douLayout: DouLayoutChannel?

  override func viewDidLoad() {
    super.viewDidLoad()
    douLayout = DouLayoutChannel(messenger: binaryMessenger, host: self)
  }

  deinit { douLayout?.close() }
}
