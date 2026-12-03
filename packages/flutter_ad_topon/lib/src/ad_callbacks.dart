import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:secmtp_sdk/at_index.dart';

/// TopOn 原始生命周期回调签名。
typedef TopOnAdCallback = void Function(AdRawCallback callback);

/// TopOn 各类广告句柄共享的基础状态与通用事件转发逻辑。
abstract class TopOnCallbackHandle {
  /// 创建句柄基类。
  TopOnCallbackHandle({required this.placementId});

  /// TopOn 广告位 ID。
  final String placementId;

  /// 核心引擎注入的原始回调接收器。
  TopOnAdCallback? onCallback;

  /// 加载完成时查询到的预估收益（micros）。
  double? estimatedRevenue;

  /// 加载完成时查询到的填充三方网络名称（包内使用）。
  String? loadedNetwork;

  /// 是否已销毁。
  bool disposed = false;

  /// 加载成功回调。
  void Function(Object response)? onLoaded;

  /// 加载失败回调。
  void Function(Object error)? onLoadFailed;

  /// 展示成功回调。
  void Function(Object response)? onDisplayed;

  /// 是否已加载失败。
  bool failed = false;

  /// 派发加载失败事件。
  void emitLoadFailed(Object error);

  /// 在加载成功后有界查询 TopOn 缓存元数据（网络名与预估收益），超时 500ms 即放行。
  Future<void> readLoadedAdInfo(AdType type) async {
    try {
      final query = switch (type) {
        AdType.interstitial => ATInterstitialManager.getInterstitialValidAds(
          placementID: placementId,
        ),
        AdType.rewarded => ATRewardedManager.getRewardedVideoValidAds(
          placementID: placementId,
        ),
        AdType.open => ATSplashManager.getSplashValidAds(
          placementID: placementId,
        ),
        AdType.banner => ATBannerManager.getBannerValidAds(
          placementID: placementId,
        ),
        AdType.native => ATNativeManager.getNativeValidAds(
          placementID: placementId,
        ),
        _ => throw UnsupportedError('TopOn does not support type=$type'),
      };
      final ads = jsonDecode(
        await query.timeout(const Duration(milliseconds: 500)),
      );
      if (disposed || ads is! List || ads.isEmpty) return;
      final firstAd = ads.first;
      if (firstAd is! Map) return;

      loadedNetwork = firstAd['network_name']?.toString().trim();
      final revenue = double.tryParse('${firstAd['publisher_revenue'] ?? 0}');
      if (revenue != null && revenue.isFinite && revenue >= 0) {
        estimatedRevenue = revenue * 1000000.0;
      }
    } catch (_) {
      // 元数据查询失败或超时不影响已经加载成功的广告正常交付。
    }
  }

  /// 派发展示收益事件。
  void emitPaid(Map extraMap) {
    if (disposed) return;
    final callback = topOnPaidCallback(
      this,
      extraMap,
      estimatedRevenue: estimatedRevenue,
    );
    if (callback != null) onCallback?.call(callback);
  }

  /// 派发点击事件。
  void emitClicked(String? network) {
    if (disposed) return;
    onCallback?.call(AdClickedCallback(this, network));
  }

  /// 派发关闭事件（内嵌广告使用）。
  void emitCloseCallback(String? network) {
    if (disposed) return;
    onCallback?.call(AdClosedCallback(this, network));
  }

  /// 派发激励奖励事件。
  void emitRewarded() {
    if (disposed) return;
    onCallback?.call(AdRewardedCallback(this, 1, null, null));
  }

  /// 清理公共回调状态。
  void disposeCallbackHandle() {
    disposed = true;
    onCallback = null;
    failed = false;
    onLoaded = null;
    onLoadFailed = null;
    onDisplayed = null;
  }
}

/// TopOn 全屏广告句柄。
class TopOnFullscreenHandle extends TopOnCallbackHandle {
  /// 创建全屏广告句柄。
  TopOnFullscreenHandle({
    required this.type,
    required super.placementId,
    required this.extraMap,
    this.sceneId,
  });

  /// 广告形式。
  final AdType type;

  /// 加载参数。
  final Map<String, Object> extraMap;

  /// 场景 ID。
  final String? sceneId;

  /// 展示失败回调。
  void Function(Object error)? onDisplayFailed;

  /// 展示关闭回调。
  void Function(Object response)? onClosed;

  /// 展示期间句柄被销毁时的结算触发器（包内使用）。
  VoidCallback? onShowDisposed;

  /// 前后台恢复兜底关闭触发器（包内使用）。
  VoidCallback? recoverDismissedShow;

  /// 是否已处于等待原生终止信号排空态（包内使用）。
  bool awaitingShowTermination = false;

  /// 是否已加载就绪。
  bool ready = false;

  /// 是否已开始展示。
  bool displayed = false;

  /// 是否已收到关闭事件。
  bool closed = false;

  /// 派发加载成功事件。
  void emitLoaded(Object response) {
    if (disposed || ready || failed) return;
    ready = true;
    onLoaded?.call(response);
  }

  @override
  void emitLoadFailed(Object error) {
    if (disposed || ready || failed) return;
    failed = true;
    onLoadFailed?.call(error);
  }

  /// 派发展示成功事件。
  void emitDisplayed(Object response) {
    if (disposed || closed || displayed) return;
    displayed = true;
    onDisplayed?.call(response);
  }

  /// 派发展示失败事件。
  void emitDisplayFailed(Object error) {
    if (disposed || closed) return;
    ready = false;
    onDisplayFailed?.call(error);
  }

  /// 派发关闭事件。
  void emitClosed(Object response) {
    if (disposed || closed) return;
    closed = true;
    ready = false;
    onClosed?.call(response);
  }

  /// 释放句柄资源并在展示等待期间触发安全结算。
  void dispose() {
    if (disposed) return;
    final pendingShowDisposed = onShowDisposed;
    onShowDisposed = null;
    recoverDismissedShow = null;
    disposeCallbackHandle();
    awaitingShowTermination = false;
    ready = false;
    displayed = false;
    closed = false;
    onDisplayFailed = null;
    onClosed = null;
    pendingShowDisposed?.call();
  }
}

/// TopOn 内嵌广告句柄基类。
abstract class TopOnInlineHandle extends TopOnCallbackHandle {
  /// 创建内嵌广告句柄。
  TopOnInlineHandle({required super.placementId});

  /// 是否已加载成功。
  bool loaded = false;

  /// 派发加载成功事件。
  void emitLoaded(Object response) {
    if (disposed || loaded) return;
    loaded = true;
    failed = false;
    onLoaded?.call(response);
  }

  @override
  void emitLoadFailed(Object error) {
    if (disposed || loaded || failed) return;
    failed = true;
    onLoadFailed?.call(error);
  }

  /// 派发曝光展示事件。
  void emitDisplayed(Object response) {
    if (disposed) return;
    onDisplayed?.call(response);
  }

  /// 释放内嵌句柄。
  void dispose() {
    if (disposed) return;
    disposeCallbackHandle();
    loaded = false;
  }
}

/// TopOn 横幅广告句柄。
class TopOnBannerHandle extends TopOnInlineHandle {
  /// 创建横幅句柄。
  TopOnBannerHandle({
    required super.placementId,
    required this.extraMap,
    required this.size,
    this.sceneId,
  });

  /// 加载参数。
  final Map<String, Object> extraMap;

  /// 横幅尺寸映射。
  final Map<String, Object> size;

  /// 场景 ID。
  final String? sceneId;
}

/// TopOn 原生信息流句柄。
class TopOnNativeHandle extends TopOnInlineHandle {
  /// 创建原生广告句柄。
  TopOnNativeHandle({
    required super.placementId,
    required this.extraMap,
    required this.isAdaptiveHeight,
    this.sceneId,
  });

  /// 加载参数。
  final Map<String, Object> extraMap;

  /// 是否自适应高度。
  final bool isAdaptiveHeight;

  /// 场景 ID。
  final String? sceneId;
}

/// 将 TopOn 收益数据转换为统一的 [AdPaidCallback]（非正数或无效货币直接忽略）。
AdPaidCallback? topOnPaidCallback(
  Object ad,
  Map extraMap, {
  double? estimatedRevenue,
}) {
  final value = double.tryParse('${extraMap['publisher_revenue']}');
  if (value == null || !value.isFinite || value <= 0) return null;

  final currency = extraMap['currency'];
  if (currency is! String || currency.isEmpty) return null;

  return AdPaidCallback(
    ad,
    value * 1000000,
    currency,
    extraMap['network_name']?.toString().trim(),
    estimatedRevenue: estimatedRevenue,
  );
}

/// TopOn 适配器封装错误对象。
class TopOnAdError {
  /// 创建 TopOn 错误描述。
  const TopOnAdError(this.message, {this.code});

  /// 错误描述文案。
  final String message;

  /// 错误码（可选）。
  final int? code;

  @override
  String toString() => message;
}

/// 管理 TopOn 进程级全局事件流，并按 `placementId` 隔离并路由到当前归属句柄。
class TopOnEventHub {
  /// 创建 TopOn 事件中心。
  TopOnEventHub({
    this.lateLoadRetention = const Duration(seconds: 30),
    AppLogger? logger,
  }) : _logger = logger ?? log;

  /// 超时后允许迟到广告进入缓存的窗口时长。
  final Duration lateLoadRetention;

  final AppLogger _logger;
  // TopOn 通用收益回调仅携带 placementID，不区分形式，故按 placementID 索引活跃句柄。
  final _handlesByPlacement = <String, TopOnCallbackHandle>{};
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _installed = false;
  bool _disposed = false;

  /// 订阅所有 TopOn 广告形式的原生事件流（幂等）。
  void install() {
    if (_installed || _disposed) return;
    _installed = true;

    _subscriptions.addAll([
      ATListenerManager.interstitialEventHandler.listen(_onInterstitial),
      ATListenerManager.rewardedVideoEventHandler.listen(_onRewarded),
      ATListenerManager.splashEventHandler.listen(_onSplash),
      ATListenerManager.bannerEventHandler.listen(_onBanner),
      ATListenerManager.nativeEventHandler.listen(_onNative),
      ATListenerManager.commonAdEventHandler.listen(_onCommon),
    ]);

    _logger.v('✅ [topon] global listeners installed');
  }

  bool _register(TopOnCallbackHandle handle) {
    if (_disposed || handle.disposed) return false;
    final owner = _handlesByPlacement[handle.placementId];
    if (owner != null && !identical(owner, handle)) return false;
    _handlesByPlacement[handle.placementId] = handle;
    return true;
  }

  /// 应用恢复前台且确认广告已关闭但未收到 SDK 关闭事件时，主动解锁宿主展示会话。
  bool recoverDismissedShow(String placementId) {
    final handle = _handlesByPlacement[placementId];
    final recover = handle is TopOnFullscreenHandle
        ? handle.recoverDismissedShow
        : null;
    if (recover == null) return false;
    recover();
    return true;
  }

  /// 注册全屏句柄占位。
  bool registerFullscreen(TopOnFullscreenHandle handle) => _register(handle);

  /// 注册横幅句柄占位。
  bool registerBanner(TopOnBannerHandle handle) => _register(handle);

  /// 注册原生句柄占位。
  bool registerNative(TopOnNativeHandle handle) => _register(handle);

  bool _unregister(TopOnCallbackHandle handle) {
    if (!identical(_handlesByPlacement[handle.placementId], handle)) {
      return false;
    }
    _handlesByPlacement.remove(handle.placementId);
    return true;
  }

  /// 释放全屏句柄并解除占位。
  void releaseFullscreen(TopOnFullscreenHandle handle) {
    _unregister(handle);
    handle.dispose();
  }

  // secmtp_sdk 的 remove 方法在 Android 上无响应返回，需火发即弃以避免卡住后续加载。
  /// 释放横幅句柄并通知原生移除横幅视图。
  void releaseBanner(TopOnBannerHandle handle) {
    if (_unregister(handle)) {
      unawaited(
        ATBannerManager.removeBannerAd(placementID: handle.placementId),
      );
    }
    handle.dispose();
  }

  /// 释放原生句柄并通知原生移除原生视图。
  void releaseNative(TopOnNativeHandle handle) {
    if (_unregister(handle)) {
      unawaited(
        ATNativeManager.removeNativeAd(placementID: handle.placementId),
      );
    }
    handle.dispose();
  }

  /// 取消所有事件流订阅并释放当前全部句柄。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();

    for (final handle in _handlesByPlacement.values.toList()) {
      switch (handle) {
        case TopOnBannerHandle():
          releaseBanner(handle);
        case TopOnNativeHandle():
          releaseNative(handle);
        case TopOnFullscreenHandle():
          releaseFullscreen(handle);
      }
    }
    _logger.v('🧹 [topon] global listeners disposed');
  }

  void _onInterstitial(ATInterstitialResponse response) {
    final handle = _handlesByPlacement[response.placementID];
    if (handle is! TopOnFullscreenHandle ||
        handle.type != AdType.interstitial) {
      return;
    }

    switch (response.interstatus) {
      case InterstitialStatus.interstitialAdDidFinishLoading:
        handle.emitLoaded(response);
        break;
      case InterstitialStatus.interstitialAdFailToLoadAD:
        handle.emitLoadFailed(_errorFor(response, 'interstitial load failed'));
        break;
      case InterstitialStatus.interstitialDidShowSucceed:
        handle.emitDisplayed(response);
        break;
      case InterstitialStatus.interstitialFailedToShow:
      case InterstitialStatus.interstitialDidFailToPlayVideo:
        handle.emitDisplayFailed(
          _errorFor(response, 'interstitial display failed'),
        );
        break;
      case InterstitialStatus.interstitialAdDidClick:
        handle.emitClicked(
          response.extraMap['network_name']?.toString().trim(),
        );
        break;
      case InterstitialStatus.interstitialAdDidClose:
        handle.emitClosed(response);
        break;
      case InterstitialStatus.interstitialAdDidReward:
        handle.emitRewarded();
        break;
      default:
        break;
    }
  }

  void _onRewarded(ATRewardResponse response) {
    final handle = _handlesByPlacement[response.placementID];
    if (handle is! TopOnFullscreenHandle || handle.type != AdType.rewarded) {
      return;
    }

    switch (response.rewardStatus) {
      case RewardedStatus.rewardedVideoDidFinishLoading:
        handle.emitLoaded(response);
        break;
      case RewardedStatus.rewardedVideoDidFailToLoad:
        handle.emitLoadFailed(_errorFor(response, 'rewarded load failed'));
        break;
      case RewardedStatus.rewardedVideoDidStartPlaying:
        handle.emitDisplayed(response);
        break;
      case RewardedStatus.rewardedVideoDidFailToPlay:
      case RewardedStatus.rewardedVideoDidAgainFailToPlay:
        handle.emitDisplayFailed(
          _errorFor(response, 'rewarded display failed'),
        );
        break;
      case RewardedStatus.rewardedVideoDidRewardSuccess:
      case RewardedStatus.rewardedVideoDidAgainRewardSuccess:
        handle.emitRewarded();
        break;
      case RewardedStatus.rewardedVideoDidClick:
      case RewardedStatus.rewardedVideoDidAgainClick:
        handle.emitClicked(
          response.extraMap['network_name']?.toString().trim(),
        );
        break;
      case RewardedStatus.rewardedVideoDidClose:
        handle.emitClosed(response);
        break;
      default:
        break;
    }
  }

  void _onSplash(ATSplashResponse response) {
    final handle = _handlesByPlacement[response.placementID];
    if (handle is! TopOnFullscreenHandle || handle.type != AdType.open) return;

    switch (response.splashStatus) {
      case SplashStatus.splashDidFinishLoading:
        handle.emitLoaded(response);
        break;
      case SplashStatus.splashDidFailToLoad:
      case SplashStatus.splashDidTimeout:
        handle.emitLoadFailed(_errorFor(response, 'splash load failed'));
        break;
      case SplashStatus.splashDidShowSuccess:
        handle.emitDisplayed(response);
        break;
      case SplashStatus.splashDidShowFailed:
        handle.emitDisplayFailed(_errorFor(response, 'splash display failed'));
        break;
      case SplashStatus.splashDidClick:
        handle.emitClicked(
          response.extraMap['network_name']?.toString().trim(),
        );
        break;
      case SplashStatus.splashDidClose:
        handle.emitClosed(response);
        break;
      case SplashStatus.splashAdDidReward:
        handle.emitRewarded();
        break;
      default:
        break;
    }
  }

  void _onBanner(ATBannerResponse response) {
    final handle = _handlesByPlacement[response.placementID];
    if (handle is! TopOnBannerHandle) return;

    switch (response.bannerStatus) {
      case BannerStatus.bannerAdDidFinishLoading:
        handle.emitLoaded(response);
        break;
      case BannerStatus.bannerAdFailToLoadAD:
        handle.emitLoadFailed(_errorFor(response, 'banner load failed'));
        break;
      case BannerStatus.bannerAdDidShowSucceed:
        handle.emitDisplayed(response);
        break;
      case BannerStatus.bannerAdDidClick:
        handle.emitClicked(
          response.extraMap['network_name']?.toString().trim(),
        );
        break;
      case BannerStatus.bannerAdTapCloseButton:
        final network = response.extraMap['network_name']?.toString().trim();
        handle.emitCloseCallback(network);
        break;
      default:
        break;
    }
  }

  void _onNative(ATNativeResponse response) {
    final handle = _handlesByPlacement[response.placementID];
    if (handle is! TopOnNativeHandle) return;

    switch (response.nativeStatus) {
      case NativeStatus.nativeAdDidFinishLoading:
        handle.emitLoaded(response);
        break;
      case NativeStatus.nativeAdFailToLoadAD:
        handle.emitLoadFailed(_errorFor(response, 'native load failed'));
        break;
      case NativeStatus.nativeAdDidShowNativeAd:
        handle.emitDisplayed(response);
        break;
      case NativeStatus.nativeAdDidClick:
        handle.emitClicked(
          response.extraMap['network_name']?.toString().trim(),
        );
        break;
      case NativeStatus.nativeAdDidActRewardSuccess:
      case NativeStatus.nativeAdDidActReward:
        handle.emitRewarded();
        break;
      case NativeStatus.nativeAdDidTapCloseButton:
        final network = response.extraMap['network_name']?.toString().trim();
        handle.emitCloseCallback(network);
        break;
      default:
        break;
    }
  }

  void _onCommon(ATCommonAdResponse response) {
    if (response.status != ATCommonAdStatus.adShowRevenuePaid) return;
    _handlesByPlacement[response.placementID]?.emitPaid(response.extraMap);
  }

  TopOnAdError _errorFor(BaseResponse response, String fallback) {
    final message = response.requestMessage.trim();
    return TopOnAdError(message.isEmpty ? fallback : message);
  }
}
