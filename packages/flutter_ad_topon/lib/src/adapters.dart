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
  TopOnEventHub get _eventHub;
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
    Stopwatch? timeSinceTimeout;
    var loadStarted = false;
    final result = await loadWithCompleter(
      unit: unit,
      timeout: timeout,
      loadTimeoutLabel: type.name,
      sourceName: source.name,
      typeName: type.name,
      logger: _logger,
      cancellationToken: cancellationToken,
      networkOf: (ad) => ad._loadedNetwork,
      estimatedRevenueOf: (ad) => ad.estimatedRevenue,
      onLateAdLoaded: (lateHandle) {
        final elapsed = timeSinceTimeout?.elapsed;
        if (cancellationToken?.isCancelled != true &&
            onLateAdLoaded != null &&
            (elapsed == null || elapsed < _eventHub.lateLoadRetention)) {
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
        // secmtp_sdk 1.0.18 does not reply to Android load* calls; fire without
        // awaiting so loadWithCompleter is never deadlocked while still
        // forwarding synchronous or platform-channel errors to onFailed.
        loadStarted = true;
        unawaited(
          Future<void>.sync(loadSdk).catchError((Object error, StackTrace _) {
            handle.emitLoadFailed(error);
          }),
        );
      },
    );

    if (!result.isSuccess) {
      if (result.error is TimeoutException) {
        // The SDK does not identify requests within a placement. Keep its
        // owner until a terminal callback, even after cache eligibility ends.
        timeSinceTimeout = Stopwatch()..start();
      } else if (!(loadStarted && result.error == 'cancelled')) {
        release(handle);
      }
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
    Duration showTimeout = const Duration(seconds: 10),
  }) : _showTimeout = showTimeout,
       _eventHub = eventHub,
       _logger = logger ?? log;

  final Duration _showTimeout;

  @override
  final AdType type;

  @override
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
    if (ad is! TopOnFullscreenHandle ||
        ad.disposed ||
        !ad.ready ||
        ad._onShowDisposed != null ||
        ad._awaitingShowTermination) {
      return AdShowResult.failure(
        error: StateError('Invalid or not ready TopOn fullscreen handle'),
        errorReason: 'invalid_topon_fullscreen_handle',
      );
    }

    final handle = ad;
    final completer = Completer<AdShowResult>();
    Timer? startTimer;
    var recoveredDismissal = false;

    void complete(AdShowResult result, {bool awaitNativeTermination = false}) {
      if (completer.isCompleted) return;
      startTimer?.cancel();
      handle._onShowDisposed = null;
      handle._recoverDismissedShow = null;
      completer.complete(result);
      if (awaitNativeTermination) {
        handle._awaitingShowTermination = true;
        handle.onCallback = null;
        handle.onDisplayed = null;
      } else {
        _eventHub.releaseFullscreen(handle);
      }
    }

    void fail(
      Object error, {
      String? reason,
      bool awaitNativeTermination = false,
    }) {
      if (completer.isCompleted) return;
      final errorReason = reason ?? error.toString();
      complete(
        AdShowResult.failure(error: error, errorReason: errorReason),
        awaitNativeTermination: awaitNativeTermination,
      );
      onCallback?.call(AdShowFailedCallback(handle, null, errorReason, null));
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
    handle._onShowDisposed = () {
      startTimer?.cancel();
      if (!completer.isCompleted) {
        completer.complete(
          AdShowResult.failure(errorReason: 'topon_show_disposed'),
        );
      }
    };
    handle.onCallback = onCallback;
    handle.onDisplayed = (response) {
      startTimer?.cancel();
      final network = networkFor(response);
      handle._recoverDismissedShow = () {
        recoveredDismissal = true;
        complete(AdShowResult.success(), awaitNativeTermination: true);
        onCallback?.call(AdClosedCallback(handle, network));
      };
      onAdShowed?.call();
      onCallback?.call(AdShowedCallback(handle, network));
    };
    handle.onDisplayFailed = (error) {
      if (handle._awaitingShowTermination) {
        _eventHub.releaseFullscreen(handle);
        return;
      }
      fail(error);
    };
    handle.onClosed = (response) {
      if (handle._awaitingShowTermination) {
        final recovered = recoveredDismissal;
        _eventHub.releaseFullscreen(handle);
        if (recovered) onClosed?.call();
        return;
      }
      final network = networkFor(response);
      complete(AdShowResult.success());
      onCallback?.call(AdClosedCallback(handle, network));
      onClosed?.call();
    };
    startTimer = Timer(_showTimeout, () {
      fail(
        TimeoutException('TopOn fullscreen show timeout'),
        reason: 'show_timeout',
        awaitNativeTermination: true,
      );
    });

    // secmtp_sdk 1.0.18 does not reply to Android show* calls; fire without
    // awaiting so show() returns completer.future and finishes on didClose.
    unawaited(
      Future<void>.sync(() => _showSdkAd(handle)).catchError((
        Object error,
        StackTrace _,
      ) {
        if (!handle.displayed) handle.emitDisplayFailed(error);
      }),
    );

    return completer.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is TopOnFullscreenHandle && !ad._awaitingShowTermination) {
      _eventHub.releaseFullscreen(ad);
    }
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

  @override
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
