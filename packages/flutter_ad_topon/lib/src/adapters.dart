part of '../flutter_ad_topon.dart';

AdLoadResult<Object> _placementUnavailable(AdType type, String id) =>
    AdLoadResult.failure(
      type: type,
      adUnitId: id,
      error: StateError(
        'TopOn SDK placement is already owned or unavailable: $id',
      ),
    );

mixin _TopOnLoader<T extends TopOnCallbackHandle> on CommonLoaderMixin<T> {
  AdType get type;
  AdSource get source;
  AppLogger get _logger;

  Future<AdLoadResult<Object>> _loadHandle({
    required T handle,
    required AdUnitConfig unit,
    required Duration timeout,
    required CancellationToken? cancellationToken,
    required void Function(Object ad, AdType type, String adUnitId)?
    onLateAdLoaded,
    required void Function(T) release,
    required Future<void> Function() loadSdk,
  }) async {
    final result = await loadWithCompleter(
      unit: unit,
      timeout: timeout,
      loadTimeoutLabel: type.name,
      sourceName: source.name,
      typeName: type.name,
      logger: _logger,
      cancellationToken: cancellationToken,
      networkOf: (ad) => ad._loadedNetwork,
      onLateAdLoaded: (lateHandle) {
        if (onLateAdLoaded != null) {
          onLateAdLoaded(lateHandle, type, unit.id);
        } else {
          release(lateHandle);
        }
      },
      startLoad: (onLoaded, onFailed) async {
        handle.onLoaded = (_) async {
          await handle._readLoadedAdInfo(type);
          if (!handle.disposed) onLoaded(handle);
        };
        handle.onLoadFailed = (error) {
          onFailed(error);
          release(handle);
        };
        await loadSdk();
      },
    );

    if (!result.isSuccess && result.error is! TimeoutException) {
      release(handle);
    }
    return result;
  }
}

/// Fullscreen adapter for TopOn interstitial, rewarded, and splash/open ads.
class TopOnFullscreenAdapter
    with
        CommonLoaderMixin<TopOnFullscreenHandle>,
        _TopOnLoader<TopOnFullscreenHandle>
    implements FullscreenAdAdapter {
  TopOnFullscreenAdapter({
    required this.type,
    required TopOnEventHub eventHub,
    AppLogger? logger,
  }) : _eventHub = eventHub,
       _logger = logger ?? log;

  @override
  final AdType type;

  final TopOnEventHub _eventHub;
  @override
  final AppLogger _logger;

  @override
  AdSource get source => AdSource.topon;

  @override
  Future<AdLoadResult<Object>> load({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback callback)? onCallback,
    void Function(Object ad, AdType type, String adUnitId)? onLateAdLoaded,
  }) {
    final options = TopOnFullscreenOptions.fromUnit(unit);
    final handle = TopOnFullscreenHandle(
      type: type,
      placementId: unit.id,
      extraMap: options.extraMap,
      sceneId: options.sceneId,
    )..onCallback = onCallback;

    if (!_eventHub.registerFullscreen(handle)) {
      handle.dispose();
      return Future.value(_placementUnavailable(type, unit.id));
    }

    return _loadHandle(
      handle: handle,
      unit: unit,
      timeout: timeout,
      cancellationToken: cancellationToken,
      onLateAdLoaded: onLateAdLoaded,
      release: _eventHub.releaseFullscreen,
      loadSdk: () => _loadSdkAd(handle),
    );
  }

  @override
  Future<AdShowResult> show({
    required PlacementType placement,
    BuildContext? context,
    required String eventName,
    required Object ad,
    VoidCallback? onAdShowed,
    VoidCallback? onClosed,
    int closePassThroughPercent = 0,
    void Function(AdRawCallback callback)? onCallback,
  }) async {
    if (ad is! TopOnFullscreenHandle || ad.disposed || !ad.ready) {
      return AdShowResult.failure(
        error: StateError('Invalid or not ready TopOn fullscreen handle'),
        errorReason: 'invalid_topon_fullscreen_handle',
      );
    }

    final handle = ad;
    final completer = Completer<AdShowResult>();

    void complete(AdShowResult result) {
      if (completer.isCompleted) return;
      _eventHub.releaseFullscreen(handle);
      completer.complete(result);
    }

    void fail(Object error) {
      if (completer.isCompleted) return;
      final reason = error.toString();
      onCallback?.call(AdShowFailedCallback(handle, null, reason, null));
      complete(AdShowResult.failure(error: error, errorReason: reason));
    }

    String? networkFor(Object response) {
      final extraMap = switch (response) {
        ATInterstitialResponse() => response.extraMap,
        ATRewardResponse() => response.extraMap,
        ATSplashResponse() => response.extraMap,
        _ => const {},
      };
      final name = extraMap['network_name']?.toString().trim();
      return name == null || name.isEmpty ? handle._loadedNetwork : name;
    }

    if (!_eventHub.registerFullscreen(handle)) {
      return AdShowResult.failure(errorReason: 'topon_placement_unavailable');
    }
    handle.onCallback = onCallback;
    handle.onDisplayed = (response) {
      onAdShowed?.call();
      onCallback?.call(AdShowedCallback(handle, networkFor(response)));
    };
    handle.onDisplayFailed = fail;
    handle.onClosed = (response) {
      onClosed?.call();
      onCallback?.call(AdClosedCallback(handle, networkFor(response)));
      complete(AdShowResult.success());
    };

    try {
      await _showSdkAd(handle);
    } catch (error) {
      fail(error);
    }

    return completer.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is TopOnFullscreenHandle) _eventHub.releaseFullscreen(ad);
  }

  Future<void> _loadSdkAd(TopOnFullscreenHandle handle) async {
    switch (type) {
      case AdType.open:
        await ATSplashManager.loadSplash(
          placementID: handle.placementId,
          extraMap: handle.extraMap,
        );
        break;
      case AdType.rewarded:
        await ATRewardedManager.loadRewardedVideo(
          placementID: handle.placementId,
          extraMap: handle.extraMap,
        );
        break;
      case AdType.interstitial:
        await ATInterstitialManager.loadInterstitialAd(
          placementID: handle.placementId,
          extraMap: handle.extraMap,
        );
        break;
      default:
        throw UnsupportedError('TopOn does not support fullscreen type=$type');
    }
  }

  Future<void> _showSdkAd(TopOnFullscreenHandle handle) async {
    final sceneId = handle.sceneId;
    switch (type) {
      case AdType.open:
        if (sceneId != null) {
          await ATSplashManager.showSceneSplash(
            placementID: handle.placementId,
            sceneID: sceneId,
          );
        } else {
          await ATSplashManager.showSplash(placementID: handle.placementId);
        }
        break;
      case AdType.rewarded:
        if (sceneId != null) {
          await ATRewardedManager.showSceneRewardedVideo(
            placementID: handle.placementId,
            sceneID: sceneId,
          );
        } else {
          await ATRewardedManager.showRewardedVideo(
            placementID: handle.placementId,
          );
        }
        break;
      case AdType.interstitial:
        if (sceneId != null) {
          await ATInterstitialManager.showSceneInterstitialAd(
            placementID: handle.placementId,
            sceneID: sceneId,
          );
        } else {
          await ATInterstitialManager.showInterstitialAd(
            placementID: handle.placementId,
          );
        }
        break;
      default:
        throw UnsupportedError('TopOn does not support fullscreen type=$type');
    }
  }
}

abstract class _TopOnInlineAdapter<T extends TopOnInlineHandle>
    with CommonLoaderMixin<T>, _TopOnLoader<T>
    implements InlineAdAdapter {
  _TopOnInlineAdapter({
    required this.type,
    required TopOnEventHub eventHub,
    AppLogger? logger,
  }) : _eventHub = eventHub,
       _logger = logger ?? log;

  @override
  final AdType type;

  final TopOnEventHub _eventHub;
  @override
  final AppLogger _logger;

  @override
  AdSource get source => AdSource.topon;

  T createHandle(AdUnitConfig unit);
  bool register(T handle);
  void release(T handle);
  Future<void> loadSdk(T handle);

  @override
  Future<AdLoadResult<Object>> prepare({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback callback)? onCallback,
    void Function(Object ad, AdType type, String adUnitId)? onLateAdLoaded,
  }) {
    final handle = createHandle(unit)..onCallback = onCallback;
    if (!register(handle)) {
      handle.dispose();
      return Future.value(_placementUnavailable(type, unit.id));
    }

    return _loadHandle(
      handle: handle,
      unit: unit,
      timeout: timeout,
      cancellationToken: cancellationToken,
      onLateAdLoaded: onLateAdLoaded,
      release: release,
      loadSdk: () => loadSdk(handle),
    );
  }

  @override
  void dispose(Object ad) {
    if (ad is T) release(ad);
  }
}

/// Inline adapter for TopOn banner ads.
class TopOnBannerAdapter extends _TopOnInlineAdapter<TopOnBannerHandle> {
  TopOnBannerAdapter({required super.eventHub, super.logger})
    : super(type: AdType.banner);

  @override
  TopOnBannerHandle createHandle(AdUnitConfig unit) {
    final options = TopOnBannerOptions.fromUnit(unit);
    return TopOnBannerHandle(
      placementId: unit.id,
      extraMap: options.extraMap,
      size: options.size,
      sceneId: options.sceneId,
    );
  }

  @override
  bool register(TopOnBannerHandle handle) => _eventHub.registerBanner(handle);

  @override
  void release(TopOnBannerHandle handle) => _eventHub.releaseBanner(handle);

  @override
  Future<void> loadSdk(TopOnBannerHandle handle) {
    return ATBannerManager.loadBannerAd(
      placementID: handle.placementId,
      extraMap: handle.extraMap,
    );
  }
}

/// Inline adapter for TopOn native ads.
class TopOnNativeAdapter extends _TopOnInlineAdapter<TopOnNativeHandle> {
  TopOnNativeAdapter({required super.eventHub, super.logger})
    : super(type: AdType.native);

  @override
  TopOnNativeHandle createHandle(AdUnitConfig unit) {
    final options = TopOnNativeOptions.fromUnit(unit);
    return TopOnNativeHandle(
      placementId: unit.id,
      extraMap: options.extraMap,
      isAdaptiveHeight: options.isAdaptiveHeight,
      sceneId: options.sceneId,
    );
  }

  @override
  bool register(TopOnNativeHandle handle) => _eventHub.registerNative(handle);

  @override
  void release(TopOnNativeHandle handle) => _eventHub.releaseNative(handle);

  @override
  Future<void> loadSdk(TopOnNativeHandle handle) {
    return ATNativeManager.loadNativeAd(
      placementID: handle.placementId,
      extraMap: handle.extraMap,
    );
  }
}
