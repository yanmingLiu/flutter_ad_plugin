import 'dart:async';

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

import 'ad_callbacks.dart';

/// MAX 横幅与 MREC 广告适配器。
class MaxBannerAdapter
    with CommonLoaderMixin<MaxBannerHandle>
    implements InlineAdAdapter {
  /// 创建 MAX 横幅适配器。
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

        try {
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
        } catch (_) {
          cancelLateLoadTimer();
          _eventHub.registry.unregisterBanner(handle);
          handle.dispose();
          rethrow;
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

/// MAX 全屏广告适配器（开屏、插屏、激励视频）。
///
/// 使用 [FullscreenShowSession] 收口启动超时、排空保护、恢复解锁与销毁结算逻辑。
class MaxFullscreenAdapter
    with CommonLoaderMixin<MaxFullscreenHandle>
    implements FullscreenAdAdapter {
  /// 创建 MAX 全屏广告适配器。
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
        handle.onLoaded = (ad) => onLoaded(handle);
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
        // 全屏回调仅携带 adUnitId；超时后继续保留归属，直到原生彻底终止本次请求。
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
        ad.onShowDisposed != null ||
        ad.awaitingShowTermination) {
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

    late final FullscreenShowSession session;
    session = FullscreenShowSession(
      disposedReason: 'max_show_disposed',
      onAdShowed: onAdShowed,
      onClosed: onClosed,
      onRelease: () {
        session.cancelWatchdog();
        _eventHub.registry.unregisterFullscreen(handle);
        handle.dispose();
      },
      onEnterDrain: () {
        // 解除展示期间监听并保留单元归属，防止迟到的原生终止信号错误路由到后续展示。
        handle.awaitingShowTermination = true;
        handle.onShowDisposed = null;
        handle.recoverDismissedShow = null;
        handle.onDisplayed = null;
        handle.onRewarded = null;
        handle.onCallback = null;
      },
    );

    handle.onShowDisposed = session.handleDisposed;

    try {
      final ready = await Future.any<bool?>([
        _isSdkAdReady(handle.adUnitId),
        session.future.then((_) => null),
      ]).timeout(_showTimeout);
      if (handle.disposed) return await session.future;
      if (ready != true) {
        const message = 'MAX fullscreen ad is not ready';
        session.completeFailed(
          StateError(message),
          errorReason: 'ad_not_ready',
          onFailedCallback: () => onCallback?.call(
            AdShowFailedCallback(
              handle,
              null,
              message,
              handle.lastAd?.networkName,
            ),
          ),
        );
        return await session.future;
      }
    } catch (error) {
      session.completeFailed(
        error,
        onFailedCallback: () => onCallback?.call(
          AdShowFailedCallback(
            handle,
            null,
            error.toString(),
            handle.lastAd?.networkName,
          ),
        ),
      );
      return await session.future;
    }

    handle.onCallback = onCallback;
    handle.onDisplayed = (maxAd) {
      session.markDisplayed(
        onBeforeShowed: () {
          handle.recoverDismissedShow = () {
            session.recoverDismissed(
              onRecoveredCloseCallback: () =>
                  onCallback?.call(AdClosedCallback(handle, maxAd.networkName)),
            );
          };
        },
        onAfterDisplayed: () {
          onCallback?.call(AdShowedCallback(handle, maxAd.networkName));
        },
      );
    };
    handle.onDisplayFailed = (maxAd, error) {
      session.completeFailed(
        error,
        errorReason: error.message,
        onFailedCallback: () => onCallback?.call(
          AdShowFailedCallback(
            handle,
            error.code.value,
            error.message,
            maxAd.networkName,
          ),
        ),
      );
    };
    handle.onHidden = (maxAd) {
      session.completeClosed(
        onCloseCallback: () =>
            onCallback?.call(AdClosedCallback(handle, maxAd.networkName)),
      );
    };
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

    const timeoutMessage = 'MAX fullscreen show timeout';
    session.startWatchdog(
      timeout: _showTimeout,
      timeoutMessage: timeoutMessage,
      onTimeoutCallback: (error, reason) {
        onCallback?.call(
          AdShowFailedCallback(
            handle,
            null,
            timeoutMessage,
            handle.lastAd?.networkName,
          ),
        );
      },
    );

    try {
      _showSdkAd(handle);
    } catch (error) {
      session.completeFailed(
        error,
        onFailedCallback: () => onCallback?.call(
          AdShowFailedCallback(handle, null, error.toString(), null),
        ),
      );
    }

    return session.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is! MaxFullscreenHandle || ad.awaitingShowTermination) return;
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

/// MAX 原生信息流适配器。
class MaxNativeAdapter implements InlineAdAdapter {
  /// 创建 MAX 原生适配器。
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
