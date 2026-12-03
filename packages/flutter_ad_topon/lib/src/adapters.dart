import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:secmtp_sdk/at_index.dart';

import 'ad_callbacks.dart';
import 'options.dart';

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
      networkOf: (ad) => ad.loadedNetwork,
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
          await handle.readLoadedAdInfo(type);
          if (!handle.disposed) onLoaded(handle);
        };
        handle.onLoadFailed = (error) {
          onFailed(error);
          release(handle);
        };
        // secmtp_sdk 1.0.18 在 Android 上不回复 load* 调用；不 await 以防死锁，
        // 同时将同步或通道异常转发给 onFailed。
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
        // SDK 回调不区分同 placement 下多次请求，超时后需继续占位至收到终止信号。
        timeSinceTimeout = Stopwatch()..start();
      } else if (!(loadStarted && result.error == 'cancelled')) {
        release(handle);
      }
    }
    return result;
  }
}

/// TopOn 全屏广告适配器（开屏、插屏、激励视频）。
///
/// 通过 [FullscreenShowSession] 统一管理启动超时看门狗、恢复兜底、排空与销毁结算。
class TopOnFullscreenAdapter
    with
        CommonLoaderMixin<TopOnFullscreenHandle>,
        _TopOnLoader<TopOnFullscreenHandle>
    implements FullscreenAdAdapter {
  /// 创建 TopOn 全屏适配器。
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
        ad.onShowDisposed != null ||
        ad.awaitingShowTermination) {
      return AdShowResult.failure(
        error: StateError('Invalid or not ready TopOn fullscreen handle'),
        errorReason: 'invalid_topon_fullscreen_handle',
      );
    }

    final handle = ad;
    if (!_eventHub.registerFullscreen(handle)) {
      return AdShowResult.failure(errorReason: 'topon_placement_unavailable');
    }

    String? networkFor(Object response) {
      final extraMap = switch (response) {
        ATInterstitialResponse() => response.extraMap,
        ATRewardResponse() => response.extraMap,
        ATSplashResponse() => response.extraMap,
        _ => const {},
      };
      final name = extraMap['network_name']?.toString().trim();
      return name == null || name.isEmpty ? handle.loadedNetwork : name;
    }

    late final FullscreenShowSession session;
    session = FullscreenShowSession(
      disposedReason: 'topon_show_disposed',
      onAdShowed: onAdShowed,
      onClosed: onClosed,
      onRelease: () => _eventHub.releaseFullscreen(handle),
      onEnterDrain: () {
        handle.awaitingShowTermination = true;
        handle.onShowDisposed = null;
        handle.recoverDismissedShow = null;
        handle.onCallback = null;
        handle.onDisplayed = null;
      },
    );

    handle.onShowDisposed = session.handleDisposed;
    handle.onCallback = onCallback;
    handle.onDisplayed = (response) {
      final network = networkFor(response);
      session.markDisplayed(
        onBeforeShowed: () {
          handle.recoverDismissedShow = () {
            session.recoverDismissed(
              onRecoveredCloseCallback: () =>
                  onCallback?.call(AdClosedCallback(handle, network)),
            );
          };
        },
        onAfterDisplayed: () {
          onCallback?.call(AdShowedCallback(handle, network));
        },
      );
    };
    handle.onDisplayFailed = (error) {
      session.completeFailed(
        error,
        onFailedCallback: () => onCallback?.call(
          AdShowFailedCallback(handle, null, error.toString(), null),
        ),
      );
    };
    handle.onClosed = (response) {
      final network = networkFor(response);
      session.completeClosed(
        onCloseCallback: () =>
            onCallback?.call(AdClosedCallback(handle, network)),
      );
    };

    session.startWatchdog(
      timeout: _showTimeout,
      timeoutMessage: 'TopOn fullscreen show timeout',
      onTimeoutCallback: (error, reason) {
        onCallback?.call(AdShowFailedCallback(handle, null, reason, null));
      },
    );

    // secmtp_sdk 1.0.18 在 Android 上不回复 show* 调用；火发即弃并等待关闭或失败回调。
    unawaited(
      Future<void>.sync(() => _showSdkAd(handle)).catchError((
        Object error,
        StackTrace _,
      ) {
        if (!handle.displayed) handle.emitDisplayFailed(error);
      }),
    );

    return session.future;
  }

  @override
  void dispose(Object ad) {
    if (ad is TopOnFullscreenHandle && !ad.awaitingShowTermination) {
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

/// TopOn 横幅广告适配器。
class TopOnBannerAdapter extends _TopOnInlineAdapter<TopOnBannerHandle> {
  /// 创建横幅适配器。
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

/// TopOn 原生信息流适配器。
class TopOnNativeAdapter extends _TopOnInlineAdapter<TopOnNativeHandle> {
  /// 创建原生适配器。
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
