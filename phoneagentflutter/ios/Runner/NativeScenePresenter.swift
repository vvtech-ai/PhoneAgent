import Flutter
import UIKit

/// Resolve at invocation time: engine registration precedes a scene's visible UI.
enum NativeScenePresenter {
  static func resolve(_ registrar: FlutterPluginRegistrar?, fallback: UIViewController?) -> UIViewController? {
    let controller = registrar != nil ? registrar?.viewController : fallback
    guard let controller = controller, let window = controller.viewIfLoaded?.window else { return nil }
    if let scene = window.windowScene,
       scene.activationState == .unattached || scene.activationState == .background { return nil }
    return controller
  }
}
