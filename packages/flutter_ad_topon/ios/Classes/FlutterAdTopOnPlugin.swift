import AppTrackingTransparency
import Flutter
import ObjectiveC
import UIKit

/// TopOn 调试面板原生 iOS 桥接插件。
@objc(FlutterAdTopOnPlugin)
public final class FlutterAdTopOnPlugin: NSObject, FlutterPlugin {
  private static let debuggerChannelName = "flutter_ad_topon/debugger"
  private static let showDebuggerMethodName = "showDebuggerInViewController:showType:debugkey:"

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: debuggerChannelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = FlutterAdTopOnPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "open" else {
      result(FlutterMethodNotImplemented)
      return
    }

    guard let debugKey = call.arguments as? String, !debugKey.isEmpty else {
      result(
        FlutterError(
          code: "MISSING_DEBUG_KEY",
          message: "TopOn SDK Debug Key is required",
          details: nil
        )
      )
      return
    }

    let sharedSelector = NSSelectorFromString("sharedInstance")
    let showSelector = NSSelectorFromString(Self.showDebuggerMethodName)
    guard
      let debuggerClass = NSClassFromString("ATDebuggerAPI") as? NSObject.Type,
      debuggerClass.responds(to: sharedSelector),
      let debugger = debuggerClass.perform(sharedSelector)?.takeUnretainedValue() as? NSObject,
      debugger.responds(to: showSelector),
      let imp = class_getMethodImplementation(object_getClass(debugger), showSelector)
    else {
      result(
        FlutterError(
          code: "DEBUGGER_UNAVAILABLE",
          message: "Run pod install with ENABLE_TOPON_DEBUG_UI=1",
          details: nil
        )
      )
      return
    }

    typealias ShowDebuggerFn = @convention(c) (AnyObject, Selector, UIViewController, Int, NSString) -> Void
    let showDebugger = unsafeBitCast(imp, to: ShowDebuggerFn.self)

    let present: () -> Void = { [weak self] in
      guard let presenter = self?.activePresenter() else {
        result(
          FlutterError(
            code: "PRESENTER_UNAVAILABLE",
            message: "No active iOS presenter",
            details: nil
          )
        )
        return
      }
      // 1 对应原生的 ATShowDebugUIPresent。
      showDebugger(debugger, showSelector, presenter, 1, debugKey as NSString)
      result(nil)
    }

    let usage = Bundle.main.object(forInfoDictionaryKey: "NSUserTrackingUsageDescription") as? String
    if let usage, !usage.isEmpty, ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
      ATTrackingManager.requestTrackingAuthorization { _ in
        DispatchQueue.main.async(execute: present)
      }
    } else {
      present()
    }
  }

  private func activePresenter() -> UIViewController? {
    for scene in UIApplication.shared.connectedScenes {
      guard
        scene.activationState == .foregroundActive,
        let windowScene = scene as? UIWindowScene,
        var presenter = windowScene.keyWindow?.rootViewController
      else {
        continue
      }
      while let next = presenter.presentedViewController {
        presenter = next
      }
      return presenter
    }
    return nil
  }
}
