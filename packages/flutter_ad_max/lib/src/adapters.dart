part of '../flutter_ad_max.dart';

/// Inline adapter for MAX banner and MREC preloading.
class MaxBannerAdapter
    with CommonLoaderMixin<MaxBannerHandle>
    implements InlineAdAdapter {
  MaxBannerAdapter({
    required MaxEventHub eventHub,
    AppLogger? logger,
    Duration lateLoadRetention = const Duration(seconds: 60),
  }) : _eventHub = eventHub,
       _logger = logger ?? log,
       _lateLoadRetention = lateLoadRetention;

  final MaxEventHub _eventHub;
  final AppLogger _logger;
  final Duration _lateLoadRetention;

  @override
  AdSource get source => AdSource.max;

  @override
  AdType get type => AdType.banner;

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
    final options = MaxInlineOptions.fromUnit(unit);
    final handle = MaxBannerHandle(
      adUnitId: unit.id,
      adFormat: options.adFormat,
      isAdaptive: options.isAdaptive,
      autoRefresh: options.autoRefresh,
      placement: options.placement,
      customData: options.customData,
      extraParameters: options.extraParameters,
      localExtraParameters: options.localExtraParameters,
      width: options.width,
      height: options.height,
    );
    handle.onCallback = onCallback;
    if (!_eventHub.registry.registerBanner(handle)) {
      handle.dispose();
      return Future.value(
        AdLoadResult.failure(
          type: type,
          adUnitId: unit.id,
          error: StateError(
            'MAX banner already has a pending preload: ${unit.id}',
          ),
        ),
      );
    }

    Timer? lateLoadTimer;
    void cancelLateLoadTimer() {
      lateLoadTimer?.cancel();
      lateLoadTimer = null;
    }

    final result = loadWithCompleter(
      unit: unit,
      timeout: timeout,
      loadTimeoutLabel: 'banner',
      sourceName: source.name,
      typeName: type.name,
      logger: _logger,
      cancellationToken: cancellationToken,
      networkOf: (ad) => ad.lastAd?.networkName,
      estimatedRevenueOf: (ad) => ad.estimatedRevenue,
      onLateAdLoaded: (lateHandle) {
        cancelLateLoadTimer();
        if (onLateAdLoaded != null) {
          onLateAdLoaded(lateHandle, type, unit.id);
        } else {
          _eventHub.registry.unregisterBanner(lateHandle);
          lateHandle.dispose();
        }
      },
      startLoad: (onLoaded, onFailed) async {
        handle.onLoaded = (ad) {
          cancelLateLoadTimer();
          onLoaded(handle);
        };
        handle.onLoadFailed = (error) {
          cancelLateLoadTimer();
          _eventHub.registry.unregisterBanner(handle);
          onFailed(error);
        };

        final adViewId = await AppLovinMAX.preloadWidgetAdView(
          unit.id,
          options.adFormat,
          isAdaptive: options.isAdaptive,
          placement: options.placement,
          customData: options.customData,
          extraParameters: options.extraParameters,
          localExtraParameters: options.localExtraParameters,
        );

        if (handle.disposed || cancellationToken?.isCancelled == true) {
          if (adViewId != null) {
            await AppLovinMAX.destroyWidgetAdView(adViewId);
          }
          return;
        }
        if (adViewId == null) {
          throw StateError('MAX did not return an adViewId for ${unit.id}');
        }

        if (!_eventHub.registry.bindBannerId(handle, adViewId)) {
          await AppLovinMAX.destroyWidgetAdView(adViewId);
        }
      },
    );

    return result.then((value) {
      if (!value.isSuccess) {
        if (value.error is TimeoutException) {
          if (!handle.disposed && !handle.loaded && !handle.failed) {
            lateLoadTimer = Timer(_lateLoadRetention, () {
              if (handle.disposed || handle.loaded || handle.failed) return;
              _eventHub.registry.unregisterBanner(handle);
              handle.dispose();
            });
          }
        } else {
          cancelLateLoadTimer();
          _eventHub.registry.unregisterBanner(handle);
          handle.dispose();
        }
      }
      if (value.isSuccess) {
        cancelLateLoadTimer();
      }
      return value;
    });
  }

  @override
  void dispose(Object ad) {
    if (ad is! MaxBannerHandle) return;
    _eventHub.registry.unregisterBanner(ad);
    ad.dispose();
  }
}

/// Fullscreen adapter for MAX interstitial, rewarded, and app-open ads.
///
/// MAX reports fullscreen events through process-global listeners. This adapter
/// keeps the SDK identifier mapping and show lifecycle inside the MAX package.
class MaxFullscreenAdapter
    with CommonLoaderMixin<MaxFullscreenHandle>
    implements FullscreenAdAdapter {
  MaxFullscreenAdapter({
    required this.type,
    required MaxEventHub eventHub,
    AppLogger? logger,
    Duration lateLoadRetention = const Duration(seconds: 60),
    Duration showTimeout = const Duration(seconds: 10),
  }) : _eventHub = eventHub,
       _logger = logger ?? log,
       _lateLoadRetention = lateLoadRetention,
       _showTimeout = showTimeout;

  @override
  final AdType type;

  final MaxEventHub _eventHub;
  final AppLogger _logger;
  final Duration _lateLoadRetention;
  final Duration _showTimeout;

  @override
  AdSource get source => AdSource.max;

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
    final options = MaxFullscreenOptions.fromUnit(unit);
    final handle = MaxFullscreenHandle(
      type: type,
      adUnitId: unit.id,
      placement: options.placement,
      customData: options.customData,
    );
    handle.onCallback = onCallback;
    if (!_eventHub.registry.registerFullscreen(handle)) {
      handle.dispose();
      return Future.value(
        AdLoadResult.failure(
          type: type,
          adUnitId: unit.id,
          error: StateError('MAX fullscreen unit is already owned: ${unit.id}'),
        ),
      );
    }

    Stopwatch? timeSinceTimeout;
    var loadStarted = false;

    final result = loadWithCompleter(
      unit: unit,
      timeout: timeout,
      loadTimeoutLabel: type.name,
      sourceName: source.name,
      typeName: type.name,
      logger: _logger,
      cancellationToken: cancellationToken,
      networkOf: (ad) => ad.lastAd?.networkName,
      estimatedRevenueOf: (ad) => ad.estimatedRevenue,
      onLateAdLoaded: (lateHandle) {
        final elapsed = timeSinceTimeout?.elapsed;
        if (cancellationToken?.isCancelled != true &&
            onLateAdLoaded != null &&
            (elapsed == null || elapsed < _lateLoadRetention)) {
          onLateAdLoaded(lateHandle, type, unit.id);
        } else {
          _eventHub.registry.unregisterFullscreen(lateHandle);
          lateHandle.dispose();
        }
      },
      startLoad: (onLoaded, onFailed) async {
        handle.onLoaded = (ad) {
          onLoaded(handle);
        };
        handle.onLoadFailed = (error) {
          _eventHub.registry.unregisterFullscreen(handle);
          onFailed(error);
          handle.dispose();
        };

        _startSdkLoad(unit.id);
        loadStarted = true;
      },
    );

    return result.then((value) {
      if (value.error is TimeoutException) {
        // A fullscreen SDK callback carries only the unit ID. Keep its owner
        // until it terminates so it cannot complete a different request.
        timeSinceTimeout = Stopwatch()..start();
      } else if (!value.isSuccess &&
          !(loadStarted && value.error == 'cancelled')) {
        _eventHub.registry.unregisterFullscreen(handle);
        handle.dispose();
      }
      return value;
    });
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
    if (ad is! MaxFullscreenHandle ||
        ad.disposed ||
        ad._onShowDisposed != null ||
        ad._awaitingShowTermination) {
      return AdShowResult.failure(
        error: StateError('Invalid MAX fullscreen handle'),
        errorReason: 'invalid_max_fullscreen_handle',
      );
    }

    final handle = ad;
    if (!_eventHub.registry.registerFullscreen(handle)) {
      return AdShowResult.failure(
        error: StateError(
          'MAX fullscreen unit is already owned: ${handle.adUnitId}',
        ),
        errorReason: 'max_fullscreen_unit_busy',
      );
    }
    final completer = Completer<AdShowResult>();
    var completed = false;
    var recoveredDismissal = false;
    Timer? showStartTimer;

    void cancelShowStartTimer() {
      showStartTimer?.cancel();
      showStartTimer = null;
    }

    void cleanup() {
      cancelShowStartTimer();
      _eventHub.registry.unregisterFullscreen(handle);
      handle.dispose();
    }

    void completeFailure(
      Object error, {
      String? errorReason,
      AdShowFailedCallback? callback,
      bool awaitNativeTermination = false,
    }) {
      if (completed) return;
      completed = true;
      if (awaitNativeTermination) {
        cancelShowStartTimer();
        handle._awaitingShowTermination = true;
        handle._onShowDisposed = null;
        handle._recoverDismissedShow = null;
        handle.onDisplayed = null;
        handle.onRewarded = null;
        handle.onCallback = null;
      } else {
        cleanup();
      }
      completer.complete(
        AdShowResult.failure(
          error: error,
          errorReason: errorReason ?? error.toString(),
        ),
      );
      if (callback != null) onCallback?.call(callback);
    }

    handle._onShowDisposed = () {
      cancelShowStartTimer();
      if (completed) return;
      completed = true;
      completer.complete(
        AdShowResult.failure(errorReason: 'max_show_disposed'),
      );
    };

    try {
      final ready = await Future.any<bool?>([
        _isSdkAdReady(handle.adUnitId),
        completer.future.then((_) => null),
      ]).timeout(_showTimeout);
      if (handle.disposed) return await completer.future;
      if (ready != true) {
        const message = 'MAX fullscreen ad is not ready';
        completeFailure(
          StateError(message),
          errorReason: 'ad_not_ready',
          callback: AdShowFailedCallback(
            handle,
            null,
            message,
            handle.lastAd?.networkName,
          ),
        );
        return await completer.future;
      }
    } catch (error) {
      completeFailure(
        error,
        callback: AdShowFailedCallback(
          handle,
          null,
          error.toString(),
          handle.lastAd?.networkName,
        ),
      );
      return await completer.future;
    }

    void finishShow(MaxAd ad, {required bool nativeClosed}) {
      if (completed) {
        if (nativeClosed) {
          final recovered = recoveredDismissal;
          cleanup();
          if (recovered) onClosed?.call();
        }
        return;
      }
      completed = true;
      if (nativeClosed) {
        cleanup();
      } else {
        // Release the host session but retain the unit to drain a late hidden
        // event without routing it to a subsequent show.
        recoveredDismissal = true;
        handle._awaitingShowTermination = true;
        handle._onShowDisposed = null;
        handle._recoverDismissedShow = null;
        handle.onDisplayed = null;
        handle.onRewarded = null;
        handle.onCallback = null;
      }
      completer.complete(AdShowResult.success());
      onCallback?.call(AdClosedCallback(handle, ad.networkName));
      if (nativeClosed) onClosed?.call();
    }

    handle.onCallback = onCallback;
    handle.onDisplayed = (maxAd) {
      cancelShowStartTimer();
      handle._recoverDismissedShow = () =>
          finishShow(maxAd, nativeClosed: false);
      onAdShowed?.call();
      onCallback?.call(AdShowedCallback(handle, maxAd.networkName));
    };
    handle.onDisplayFailed = (maxAd, error) {
      if (completed) {
        final recovered = recoveredDismissal;
        cleanup();
        if (recovered) onClosed?.call();
        return;
      }
      completeFailure(
        error,
        errorReason: error.message,
        callback: AdShowFailedCallback(
          handle,
          error.code.value,
          error.message,
          maxAd.networkName,
        ),
      );
    };
    handle.onHidden = (maxAd) => finishShow(maxAd, nativeClosed: true);
    handle.onRewarded = (reward) {
      onCallback?.call(
        AdRewardedCallback(
          handle,
          reward.amount,
          reward.label,
          handle.lastAd?.networkName,
        ),
      );
    };

    showStartTimer = Timer(_showTimeout, () {
      const message = 'MAX fullscreen show timeout';
      completeFailure(
        TimeoutException(message),
        errorReason: 'show_timeout',
        awaitNativeTermination: true,
        callback: AdShowFailedCallback(
          handle,
          null,
          message,
          handle.lastAd?.networkName,
        ),
      );
    });

    try {
      _showSdkAd(handle);
    } catch (error) {
      completeFailure(
        error,
        callback: AdShowFailedCallback(handle, null, error.toString(), null),
      );
    }

    return completer.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is! MaxFullscreenHandle || ad._awaitingShowTermination) return;
    _eventHub.registry.unregisterFullscreen(ad);
    ad.dispose();
  }

  Future<bool?> _isSdkAdReady(String adUnitId) {
    switch (type) {
      case AdType.open:
        return AppLovinMAX.isAppOpenAdReady(adUnitId);
      case AdType.rewarded:
        return AppLovinMAX.isRewardedAdReady(adUnitId);
      default:
        return AppLovinMAX.isInterstitialReady(adUnitId);
    }
  }

  void _startSdkLoad(String adUnitId) {
    switch (type) {
      case AdType.open:
        AppLovinMAX.loadAppOpenAd(adUnitId);
        return;
      case AdType.rewarded:
        AppLovinMAX.loadRewardedAd(adUnitId);
        return;
      default:
        AppLovinMAX.loadInterstitial(adUnitId);
        return;
    }
  }

  void _showSdkAd(MaxFullscreenHandle handle) {
    switch (type) {
      case AdType.open:
        AppLovinMAX.showAppOpenAd(
          handle.adUnitId,
          placement: handle.placement,
          customData: handle.customData,
        );
        return;
      case AdType.rewarded:
        AppLovinMAX.showRewardedAd(
          handle.adUnitId,
          placement: handle.placement,
          customData: handle.customData,
        );
        return;
      default:
        AppLovinMAX.showInterstitial(
          handle.adUnitId,
          placement: handle.placement,
          customData: handle.customData,
        );
        return;
    }
  }
}

/// Inline adapter for MAX native ads.
///
/// MAX has no headless native load API. The SDK starts loading only after a
/// [MaxNativeAdView] is attached, so this adapter returns a controller-backed
/// handle immediately and reports the real load state from the widget listener.
class MaxNativeAdapter implements InlineAdAdapter {
  MaxNativeAdapter({AppLogger? logger}) : _logger = logger ?? log;

  final AppLogger _logger;

  @override
  AdSource get source => AdSource.max;

  @override
  AdType get type => AdType.native;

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
  }) async {
    if (cancellationToken?.isCancelled ?? false) {
      return AdLoadResult.failure(
        type: type,
        adUnitId: unit.id,
        error: 'cancelled',
      );
    }

    final options = MaxInlineOptions.fromUnit(unit);
    final handle = MaxNativeHandle(
      adUnitId: unit.id,
      controller: MaxNativeAdViewController(),
      placement: options.placement,
      customData: options.customData,
      extraParameters: options.extraParameters,
      localExtraParameters: options.localExtraParameters,
    );
    handle.onCallback = onCallback;
    _logger.v(
      '📥 [max-native] prepared id=${unit.id} '
      'placement=${placement.name}; load starts on widget attach',
    );
    return AdLoadResult.success(ad: handle, type: type, adUnitId: unit.id);
  }

  @override
  void dispose(Object ad) {
    if (ad is MaxNativeHandle) {
      ad.dispose();
    }
  }
}
