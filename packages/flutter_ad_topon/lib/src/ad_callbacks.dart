part of '../flutter_ad_topon.dart';

/// Callback used by SDK handles to emit core lifecycle events.
typedef TopOnAdCallback = void Function(AdRawCallback callback);

/// Base state shared by every TopOn handle.
abstract class TopOnCallbackHandle {
  TopOnCallbackHandle({required this.placementId});

  final String placementId;
  TopOnAdCallback? onCallback;
  double? estimatedRevenue;
  String? _loadedNetwork;
  bool disposed = false;

  void Function(Object response)? onLoaded;
  void Function(Object error)? onLoadFailed;
  void Function(Object response)? onDisplayed;
  bool failed = false;

  void emitLoadFailed(Object error);

  Future<void> _readLoadedAdInfo(AdType type) async {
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

      _loadedNetwork = firstAd['network_name']?.toString().trim();
      final revenue = double.tryParse('${firstAd['publisher_revenue'] ?? 0}');
      if (revenue != null && revenue.isFinite && revenue >= 0) {
        estimatedRevenue = revenue * 1000000.0;
      }
    } catch (_) {
      // Cached ad metadata is optional. The ad has already loaded.
    }
  }

  void emitPaid(Map extraMap) {
    if (disposed) return;
    final callback = topOnPaidCallback(
      this,
      extraMap,
      estimatedRevenue: estimatedRevenue,
    );
    if (callback != null) onCallback?.call(callback);
  }

  void emitClicked(String? network) {
    if (disposed) return;
    onCallback?.call(AdClickedCallback(this, network));
  }

  void emitCloseCallback(String? network) {
    if (disposed) return;
    onCallback?.call(AdClosedCallback(this, network));
  }

  void emitRewarded() {
    if (disposed) return;
    onCallback?.call(AdRewardedCallback(this, 1, null, null));
  }

  void disposeCallbackHandle() {
    disposed = true;
    onCallback = null;
    failed = false;
    onLoaded = null;
    onLoadFailed = null;
    onDisplayed = null;
  }
}

/// Handle returned by a TopOn fullscreen load.
class TopOnFullscreenHandle extends TopOnCallbackHandle {
  TopOnFullscreenHandle({
    required this.type,
    required super.placementId,
    required this.extraMap,
    this.sceneId,
  });

  final AdType type;
  final Map<String, Object> extraMap;
  final String? sceneId;

  void Function(Object error)? onDisplayFailed;
  void Function(Object response)? onClosed;
  VoidCallback? _onShowDisposed;
  VoidCallback? _recoverDismissedShow;
  bool _awaitingShowTermination = false;

  bool ready = false;
  bool displayed = false;
  bool closed = false;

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

  void emitDisplayed(Object response) {
    if (disposed || closed || displayed) return;
    displayed = true;
    onDisplayed?.call(response);
  }

  void emitDisplayFailed(Object error) {
    if (disposed || closed) return;
    ready = false;
    onDisplayFailed?.call(error);
  }

  void emitClosed(Object response) {
    if (disposed || closed) return;
    closed = true;
    ready = false;
    onClosed?.call(response);
  }

  void dispose() {
    if (disposed) return;
    final onShowDisposed = _onShowDisposed;
    _onShowDisposed = null;
    _recoverDismissedShow = null;
    disposeCallbackHandle();
    ready = false;
    displayed = false;
    closed = false;
    onDisplayFailed = null;
    onClosed = null;
    onShowDisposed?.call();
  }
}

/// Shared state for banner and native handles.
abstract class TopOnInlineHandle extends TopOnCallbackHandle {
  TopOnInlineHandle({required super.placementId});

  bool loaded = false;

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

  void emitDisplayed(Object response) {
    if (disposed) return;
    onDisplayed?.call(response);
  }

  void dispose() {
    if (disposed) return;
    disposeCallbackHandle();
    loaded = false;
  }
}

/// Handle returned by a TopOn banner prepare call.
class TopOnBannerHandle extends TopOnInlineHandle {
  TopOnBannerHandle({
    required super.placementId,
    required this.extraMap,
    required this.size,
    this.sceneId,
  });

  final Map<String, Object> extraMap;
  final Map<String, Object> size;
  final String? sceneId;
}

/// Handle returned by a TopOn native prepare call.
class TopOnNativeHandle extends TopOnInlineHandle {
  TopOnNativeHandle({
    required super.placementId,
    required this.extraMap,
    required this.isAdaptiveHeight,
    this.sceneId,
  });

  final Map<String, Object> extraMap;
  final bool isAdaptiveHeight;
  final String? sceneId;
}

/// Converts a TopOn revenue payload into an [AdPaidCallback].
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

/// Normalized error passed through TopOn adapters.
class TopOnAdError {
  const TopOnAdError(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;
}

/// Owns TopOn's process-global event streams and routes callbacks by placement.
class TopOnEventHub {
  TopOnEventHub({
    this.lateLoadRetention = const Duration(seconds: 30),
    AppLogger? logger,
  }) : _logger = logger ?? log;

  final Duration lateLoadRetention;
  final AppLogger _logger;
  // Paid events identify the SDK placement without its format.
  final _handlesByPlacement = <String, TopOnCallbackHandle>{};
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _installed = false;
  bool _disposed = false;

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

  bool recoverDismissedShow(String placementId) {
    final handle = _handlesByPlacement[placementId];
    final recover = handle is TopOnFullscreenHandle
        ? handle._recoverDismissedShow
        : null;
    if (recover == null) return false;
    recover();
    return true;
  }

  bool registerFullscreen(TopOnFullscreenHandle handle) => _register(handle);
  bool registerBanner(TopOnBannerHandle handle) => _register(handle);
  bool registerNative(TopOnNativeHandle handle) => _register(handle);

  bool _unregister(TopOnCallbackHandle handle) {
    if (!identical(_handlesByPlacement[handle.placementId], handle)) {
      return false;
    }
    _handlesByPlacement.remove(handle.placementId);
    return true;
  }

  void releaseFullscreen(TopOnFullscreenHandle handle) {
    _unregister(handle);
    handle.dispose();
  }

  // The SDK dispatches removal on the same channel as load. The Android
  // banner wrapper does not reply, so its Future cannot gate the next load.
  void releaseBanner(TopOnBannerHandle handle) {
    if (_unregister(handle)) {
      unawaited(
        ATBannerManager.removeBannerAd(placementID: handle.placementId),
      );
    }
    handle.dispose();
  }

  void releaseNative(TopOnNativeHandle handle) {
    if (_unregister(handle)) {
      unawaited(
        ATNativeManager.removeNativeAd(placementID: handle.placementId),
      );
    }
    handle.dispose();
  }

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
