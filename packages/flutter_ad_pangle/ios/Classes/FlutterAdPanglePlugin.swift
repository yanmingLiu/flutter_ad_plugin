import Flutter
import PAGAdSDK
import UIKit

/// Native iOS implementation of the Pangle Mediation (Ads-Global-M) Flutter plugin.
@objc(FlutterAdPanglePlugin)
public final class FlutterAdPanglePlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private static let methodChannelName = "flutter_ad_pangle/methods"
  private static let eventChannelName = "flutter_ad_pangle/events"
  private static let lateRevenueRetentionSeconds: TimeInterval = 30.0
  private static let minAppOpenTimeoutMs = 3000

  private final class AdEntry {
    let adHandle: String
    let adType: String
    let slotId: String
    let ad: AnyObject
    let delegateProxy: AdDelegateProxy
    var network: String?
    var isDismissed = false
    var isDisposed = false
    var retentionWorkItem: DispatchWorkItem?

    init(
      adHandle: String,
      adType: String,
      slotId: String,
      ad: AnyObject,
      delegateProxy: AdDelegateProxy,
      network: String?
    ) {
      self.adHandle = adHandle
      self.adType = adType
      self.slotId = slotId
      self.ad = ad
      self.delegateProxy = delegateProxy
      self.network = network
    }
  }

  /// Per-handle delegate wrapper so callbacks always isolate to their owning adHandle.
  private final class AdDelegateProxy: NSObject,
    PAGLAppOpenAdDelegate,
    PAGLInterstitialAdDelegate,
    PAGRewardedAdDelegate
  {
    private let adHandle: String
    private weak var plugin: FlutterAdPanglePlugin?

    init(adHandle: String, plugin: FlutterAdPanglePlugin) {
      self.adHandle = adHandle
      self.plugin = plugin
      super.init()
    }

    func adDidShow(_ ad: any PAGAdProtocol) {
      plugin?.handleAdShowed(adHandle: adHandle)
    }

    func adDidClick(_ ad: any PAGAdProtocol) {
      plugin?.handleAdClicked(adHandle: adHandle)
    }

    func adDidDismiss(_ ad: any PAGAdProtocol) {
      plugin?.handleAdDismissed(adHandle: adHandle)
    }

    @available(*, deprecated)
    func adDidShowFail(_ ad: any PAGAdProtocol, error: Error) {
      plugin?.handleAdShowFailed(adHandle: adHandle, error: error)
    }

    func adDidReturnRevenue(_ ad: any PAGAdProtocol, info revenueInfo: PAGAdEcpmInfo) {
      plugin?.handleAdPaid(adHandle: adHandle, info: revenueInfo)
    }

    func rewardedAd(_ rewardedAd: PAGRewardedAd, userDidEarnReward rewardModel: PAGRewardModel) {
      plugin?.handleRewardEarned(adHandle: adHandle, rewardModel: rewardModel)
    }

    func rewardedAd(_ rewardedAd: PAGRewardedAd, userEarnRewardFailWithError error: Error) {
      plugin?.handleRewardFailed(adHandle: adHandle, error: error)
    }
  }

  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private var eventSink: FlutterEventSink?
  private var entries: [String: AdEntry] = [:]
  private var inFlightLoadHandles: Set<String> = []
  private var cancelledLoadHandles: Set<String> = []

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FlutterAdPanglePlugin(messenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: instance.methodChannel)
    instance.eventChannel.setStreamHandler(instance)
  }

  private init(messenger: FlutterBinaryMessenger) {
    self.methodChannel = FlutterMethodChannel(
      name: Self.methodChannelName,
      binaryMessenger: messenger
    )
    self.eventChannel = FlutterEventChannel(
      name: Self.eventChannelName,
      binaryMessenger: messenger
    )
    super.init()
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    runOnMain {
      self.eventSink = events
    }
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    runOnMain {
      self.eventSink = nil
    }
    return nil
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]

    switch call.method {
    case "initialize":
      handleInitialize(args: args, result: result)
    case "loadAd":
      handleLoadAd(args: args, result: result)
    case "isReady":
      handleIsReady(args: args, result: result)
    case "showAd":
      handleShowAd(args: args, result: result)
    case "disposeAd":
      handleDisposeAd(args: args, result: result)
    case "disposeAll":
      handleDisposeAll(result: result)
    case "showDebugger":
      handleShowDebugger(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleInitialize(args: [String: Any], result: @escaping FlutterResult) {
    guard let appId = args["appId"] as? String, !appId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "appId cannot be empty", details: nil))
      return
    }
    let logEnabled = (args["logEnabled"] as? Bool) ?? false
    let privacy = args["privacy"] as? [String: Any]
    let childDirected = numberArgument(privacy?["childDirected"])
    let gdprConsent = numberArgument(privacy?["gdprConsent"])
    let doNotSell = numberArgument(privacy?["doNotSell"])
    let paConsent = numberArgument(privacy?["paConsent"])

    runOnMain {
      let config = PAGConfig.share()
      PAGMediationBridge.configure(
        config,
        appID: appId,
        debugLog: logEnabled,
        childDirected: childDirected,
        gdprConsent: gdprConsent,
        doNotSell: doNotSell,
        paConsent: paConsent
      )

      var didComplete = false
      PAGMediationBridge.start(withMediationConfig: config) { _, error in
        DispatchQueue.main.async {
          guard !didComplete else { return }
          didComplete = true
          if let error = error as NSError? {
            result(
              FlutterError(
                code: "\(error.code)",
                message: error.localizedDescription,
                details: ["domain": error.domain]
              )
            )
            return
          }
          result([
            "sdkVersion": PAGMediationBridge.sdkVersion(),
            "mediationVersion": PAGMediationBridge.mediationVersion(),
            "isMediationWorkable": PAGMediationBridge.isMediationWorkable(),
          ])
        }
      }
    }
  }

  private func handleLoadAd(args: [String: Any], result: @escaping FlutterResult) {
    guard let adHandle = args["adHandle"] as? String, !adHandle.isEmpty else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "adHandle cannot be empty", details: nil))
      return
    }
    guard let adType = args["adType"] as? String, !adType.isEmpty else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "adType cannot be empty", details: nil))
      return
    }
    guard let slotId = args["slotId"] as? String, !slotId.isEmpty else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "slotId cannot be empty", details: nil))
      return
    }
    let timeoutMs = (args["timeoutMs"] as? NSNumber)?.intValue

    runOnMain { [self] in
      self.cancelledLoadHandles.remove(adHandle)
      self.disposeEntry(forHandle: adHandle)
      var didComplete = false

      switch adType {
      case "open":
        self.inFlightLoadHandles.insert(adHandle)
        let request = PAGAppOpenRequest()
        let effectiveMs = max(timeoutMs ?? Self.minAppOpenTimeoutMs, Self.minAppOpenTimeoutMs)
        request.timeout = TimeInterval(effectiveMs) / 1000.0
        PAGLAppOpenAd.load(withSlotID: slotId, request: request) { [weak self] ad, error in
          self?.finishLoad(
            adHandle: adHandle,
            adType: adType,
            slotId: slotId,
            ad: ad,
            error: error,
            onResult: { payload in
              guard !didComplete else { return }
              didComplete = true
              result(payload)
            }
          )
        }
      case "interstitial":
        self.inFlightLoadHandles.insert(adHandle)
        PAGLInterstitialAd.load(withSlotID: slotId, request: PAGInterstitialRequest()) { [weak self] ad, error in
          self?.finishLoad(
            adHandle: adHandle,
            adType: adType,
            slotId: slotId,
            ad: ad,
            error: error,
            onResult: { payload in
              guard !didComplete else { return }
              didComplete = true
              result(payload)
            }
          )
        }
      case "rewarded":
        self.inFlightLoadHandles.insert(adHandle)
        PAGRewardedAd.load(withSlotID: slotId, request: PAGRewardedRequest()) { [weak self] ad, error in
          self?.finishLoad(
            adHandle: adHandle,
            adType: adType,
            slotId: slotId,
            ad: ad,
            error: error,
            onResult: { payload in
              guard !didComplete else { return }
              didComplete = true
              result(payload)
            }
          )
        }
      default:
        result(FlutterError(code: "UNSUPPORTED_AD_TYPE", message: "Unsupported adType: \(adType)", details: nil))
      }
    }
  }

  private func finishLoad(
    adHandle: String,
    adType: String,
    slotId: String,
    ad: AnyObject?,
    error: Error?,
    onResult: @escaping (Any?) -> Void
  ) {
    DispatchQueue.main.async {
      self.inFlightLoadHandles.remove(adHandle)
      let wasCancelled = self.cancelledLoadHandles.remove(adHandle) != nil
      if wasCancelled {
        onResult(FlutterError(code: "CANCELLED", message: "Ad load was disposed before completion", details: nil))
        return
      }
      if let error = error as NSError? {
        onResult(
          FlutterError(
            code: "\(error.code)",
            message: error.localizedDescription,
            details: ["domain": error.domain]
          )
        )
        return
      }
      guard let ad = ad else {
        onResult(FlutterError(code: "LOAD_FAILED", message: "Ad object is nil", details: nil))
        return
      }

      let ecpmInfo = PAGMediationBridge.winEcpm(forAd: ad)
      let ecpmDict = PAGMediationBridge.dictionary(from: ecpmInfo)
      let initialNetwork = self.normalizedNonEmpty(ecpmDict["network"] as? String)

      let proxy = AdDelegateProxy(adHandle: adHandle, plugin: self)
      self.attachDelegate(proxy, to: ad, adType: adType)
      let entry = AdEntry(
        adHandle: adHandle,
        adType: adType,
        slotId: slotId,
        ad: ad,
        delegateProxy: proxy,
        network: initialNetwork
      )
      self.entries[adHandle] = entry

      onResult(ecpmDict)
    }
  }

  private func handleIsReady(args: [String: Any], result: @escaping FlutterResult) {
    guard let adHandle = args["adHandle"] as? String, !adHandle.isEmpty else {
      result(false)
      return
    }
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed, !entry.isDismissed else {
        result(false)
        return
      }
      result(PAGMediationBridge.isAdReady(entry.ad))
    }
  }

  private func handleShowAd(args: [String: Any], result: @escaping FlutterResult) {
    guard let adHandle = args["adHandle"] as? String, !adHandle.isEmpty else {
      result(false)
      return
    }
    runOnMain {
      guard let entry = self.entries[adHandle],
            !entry.isDisposed,
            !entry.isDismissed else {
        result(false)
        return
      }
      if let adType = args["adType"] as? String, !adType.isEmpty, adType != entry.adType {
        result(false)
        return
      }
      guard PAGMediationBridge.isAdReady(entry.ad),
            let presenter = self.topPresentableViewController() else {
        result(false)
        return
      }
      result(PAGMediationBridge.presentAd(entry.ad, from: presenter))
    }
  }

  private func handleDisposeAd(args: [String: Any], result: @escaping FlutterResult) {
    guard let adHandle = args["adHandle"] as? String, !adHandle.isEmpty else {
      result(nil)
      return
    }
    runOnMain {
      if self.inFlightLoadHandles.contains(adHandle) {
        self.cancelledLoadHandles.insert(adHandle)
      }
      self.disposeEntry(forHandle: adHandle)
      result(nil)
    }
  }

  private func handleDisposeAll(result: @escaping FlutterResult) {
    runOnMain {
      for key in self.inFlightLoadHandles {
        self.cancelledLoadHandles.insert(key)
      }
      let keys = Array(self.entries.keys)
      for key in keys {
        self.disposeEntry(forHandle: key)
      }
      result(nil)
    }
  }

  private func handleShowDebugger(result: @escaping FlutterResult) {
    runOnMain {
      result(PAGMediationBridge.startVisualDebug())
    }
  }

  private func handleAdShowed(adHandle: String) {
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed else { return }
      self.emitEntryEvent(entry, event: "showed")
    }
  }

  private func handleAdClicked(adHandle: String) {
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed else { return }
      self.emitEntryEvent(entry, event: "clicked")
    }
  }

  private func handleAdDismissed(adHandle: String) {
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed, !entry.isDismissed else { return }
      entry.isDismissed = true
      self.emitEntryEvent(entry, event: "dismissed")
      self.scheduleRetentionCleanup(for: entry)
    }
  }

  private func handleAdShowFailed(adHandle: String, error: Error) {
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed, !entry.isDismissed else { return }
      entry.isDismissed = true
      let nsError = error as NSError
      self.emitEntryEvent(
        entry,
        event: "showFailed",
        extra: [
          "errorCode": "\(nsError.code)",
          "errorMessage": nsError.localizedDescription,
        ]
      )
      self.disposeEntry(forHandle: adHandle)
    }
  }

  private func handleAdPaid(adHandle: String, info: PAGAdEcpmInfo) {
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed else { return }
      let ecpmDict = PAGMediationBridge.dictionary(from: info)
      self.emitEntryEvent(entry, event: "paid", extra: ecpmDict)
    }
  }

  private func handleRewardEarned(adHandle: String, rewardModel: PAGRewardModel) {
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed else { return }
      self.emitEntryEvent(
        entry,
        event: "rewarded",
        extra: [
          "rewardAmount": rewardModel.rewardAmount,
          "rewardName": rewardModel.rewardName,
        ]
      )
    }
  }

  private func handleRewardFailed(adHandle: String, error: Error) {
    runOnMain {
      guard let entry = self.entries[adHandle], !entry.isDisposed else { return }
      let nsError = error as NSError
      self.emitEntryEvent(
        entry,
        event: "rewardFailed",
        extra: [
          "errorCode": "\(nsError.code)",
          "errorMessage": nsError.localizedDescription,
        ]
      )
    }
  }

  private func emitEntryEvent(_ entry: AdEntry, event: String, extra: [String: Any] = [:]) {
    var payload: [String: Any] = [
      "adHandle": entry.adHandle,
      "event": event,
    ]
    for (key, value) in extra {
      payload[key] = value
    }
    // Prefer the network parsed from this SDK callback. If this callback does
    // not expose it, keep the latest network already known for the adHandle.
    let callbackNetwork = normalizedNonEmpty(payload["network"] as? String)
      ?? normalizedNonEmpty(
        PAGMediationBridge.dictionary(
          from: PAGMediationBridge.winEcpm(forAd: entry.ad)
        )["network"] as? String
      )
      ?? entry.network
    if let callbackNetwork {
      entry.network = callbackNetwork
      payload["network"] = callbackNetwork
    } else {
      payload["network"] = NSNull()
    }
    emitEvent(payload)
  }

  private func normalizedNonEmpty(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
          !trimmed.isEmpty else {
      return nil
    }
    return trimmed
  }

  private func scheduleRetentionCleanup(for entry: AdEntry) {
    entry.retentionWorkItem?.cancel()
    let adHandle = entry.adHandle
    let workItem = DispatchWorkItem { [weak self] in
      guard let self, let current = self.entries[adHandle], current === entry else { return }
      self.disposeEntry(forHandle: adHandle)
    }
    entry.retentionWorkItem = workItem
    DispatchQueue.main.asyncAfter(
      deadline: .now() + Self.lateRevenueRetentionSeconds,
      execute: workItem
    )
  }

  private func disposeEntry(forHandle adHandle: String) {
    guard let entry = entries.removeValue(forKey: adHandle) else { return }
    entry.isDisposed = true
    entry.retentionWorkItem?.cancel()
    entry.retentionWorkItem = nil
    detachDelegate(from: entry.ad, adType: entry.adType)
  }

  private func attachDelegate(_ delegate: AdDelegateProxy, to ad: AnyObject, adType: String) {
    switch adType {
    case "open":
      (ad as? PAGLAppOpenAd)?.delegate = delegate
    case "interstitial":
      (ad as? PAGLInterstitialAd)?.delegate = delegate
    case "rewarded":
      (ad as? PAGRewardedAd)?.delegate = delegate
    default:
      break
    }
  }

  private func detachDelegate(from ad: AnyObject, adType: String) {
    switch adType {
    case "open":
      (ad as? PAGLAppOpenAd)?.delegate = nil
    case "interstitial":
      (ad as? PAGLInterstitialAd)?.delegate = nil
    case "rewarded":
      (ad as? PAGRewardedAd)?.delegate = nil
    default:
      break
    }
  }

  private func emitEvent(_ payload: [String: Any]) {
    if Thread.isMainThread {
      eventSink?(payload)
    } else {
      DispatchQueue.main.async { [weak self] in
        self?.eventSink?(payload)
      }
    }
  }

  private func runOnMain(_ block: @escaping () -> Void) {
    if Thread.isMainThread {
      block()
    } else {
      DispatchQueue.main.async(execute: block)
    }
  }

  private func numberArgument(_ value: Any?) -> NSNumber? {
    if value is Bool {
      return nil
    }
    if let number = value as? NSNumber {
      return number
    }
    if let intValue = value as? Int {
      return NSNumber(value: intValue)
    }
    return nil
  }

  private func topPresentableViewController() -> UIViewController? {
    let window = activeKeyWindow()
    guard let root = window?.rootViewController,
          root.viewIfLoaded?.window != nil else {
      return nil
    }
    var current: UIViewController = root
    while let presented = current.presentedViewController {
      current = presented
    }
    if current.isBeingDismissed || current.isBeingPresented {
      return nil
    }
    return current
  }

  private func activeKeyWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }
    for scene in scenes {
      if let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) {
        return keyWindow
      }
    }
    for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
      if let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) {
        return keyWindow
      }
    }
    return nil
  }
}
