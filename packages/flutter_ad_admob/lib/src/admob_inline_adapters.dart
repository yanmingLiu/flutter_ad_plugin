import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_platform.dart';
import 'native_ad_view.dart';

/// AdMob 原生广告适配器，同时实现全屏原生路由渲染能力。
class AdmobNativeAdapter implements InlineAdAdapter, FullscreenAdPresenter {
  /// 创建 AdMob 原生广告适配器。
  AdmobNativeAdapter({AppLogger? logger}) : _logger = logger ?? log;

  final AppLogger _logger;

  static const _fullScreenFactoryId = 'fullScreenNative';
  static const _homeFactoryId = 'homeListTile';

  @override
  AdSource get source => AdSource.admob;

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
  }) {
    return _loadInlineAd(
      placement: placement,
      unit: unit,
      type: type,
      timeout: timeout,
      logger: _logger,
      cancellationToken: cancellationToken,
      onLateAdLoaded: onLateAdLoaded,
      createAd: (onLoaded, onFailed) => NativeAd(
        adUnitId: unit.id,
        factoryId:
            unit.factoryId ??
            (renderAsFullscreen ? _fullScreenFactoryId : _homeFactoryId),
        nativeAdOptions: renderAsFullscreen
            ? NativeAdOptions(
                adChoicesPlacement: AdChoicesPlacement.topLeftCorner,
              )
            : null,
        request: const AdRequest(),
        listener: NativeAdListener(
          onAdLoaded: onLoaded,
          onAdFailedToLoad: onFailed,
          onAdClicked: (ad) =>
              onCallback?.call(AdClickedCallback(ad, admobNetworkName(ad))),
          onAdImpression: (ad) =>
              onCallback?.call(AdImpressionCallback(ad, admobNetworkName(ad))),
          onPaidEvent: (ad, valueMicros, precision, currencyCode) {
            onCallback?.call(
              AdPaidCallback(
                ad,
                valueMicros,
                currencyCode,
                admobNetworkName(ad),
              ),
            );
          },
        ),
      ),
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
    final navigator = context == null || !context.mounted
        ? null
        : Navigator.maybeOf(context, rootNavigator: true);
    if (ad is! NativeAd || navigator == null) {
      return AdShowResult.failure(
        errorReason: 'native_fullscreen_presenter_unavailable',
      );
    }

    final route = MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (context) => Scaffold(
        appBar: AppBar(leading: const CloseButton()),
        body: SafeArea(child: NativeAdView(ad: ad, expand: true)),
      ),
    );
    final closed = navigator.push(route);
    onCallback?.call(AdShowedCallback(ad, admobNetworkName(ad)));
    onAdShowed?.call();
    await closed;
    await route.completed;
    final network = admobNetworkName(ad);
    await ad.dispose();
    onCallback?.call(AdClosedCallback(ad, network));
    onClosed?.call();
    return AdShowResult.success();
  }

  @override
  void dispose(Object ad) {
    if (ad is NativeAd) {
      unawaited(ad.dispose());
    }
  }
}

/// AdMob 横幅广告适配器。
class AdmobBannerAdapter implements InlineAdAdapter {
  /// 创建 AdMob 横幅广告适配器。
  AdmobBannerAdapter({AppLogger? logger}) : _logger = logger ?? log;

  final AppLogger _logger;

  @override
  AdSource get source => AdSource.admob;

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
    return _loadInlineAd(
      placement: placement,
      unit: unit,
      type: type,
      timeout: timeout,
      logger: _logger,
      cancellationToken: cancellationToken,
      onLateAdLoaded: onLateAdLoaded,
      createAd: (onLoaded, onFailed) => BannerAd(
        adUnitId: unit.id,
        size: AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: onLoaded,
          onAdFailedToLoad: onFailed,
          onAdClicked: (ad) =>
              onCallback?.call(AdClickedCallback(ad, admobNetworkName(ad))),
          onAdImpression: (ad) =>
              onCallback?.call(AdImpressionCallback(ad, admobNetworkName(ad))),
          onPaidEvent: (ad, valueMicros, precision, currencyCode) {
            onCallback?.call(
              AdPaidCallback(
                ad,
                valueMicros,
                currencyCode,
                admobNetworkName(ad),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose(Object ad) {
    if (ad is BannerAd) {
      unawaited(ad.dispose());
    }
  }
}

Future<AdLoadResult<Object>> _loadInlineAd({
  required PlacementType placement,
  required AdUnitConfig unit,
  required AdType type,
  required Duration timeout,
  required AppLogger logger,
  required CancellationToken? cancellationToken,
  required void Function(Object ad, AdType type, String adUnitId)?
  onLateAdLoaded,
  required AdWithView Function(
    void Function(Ad ad) onLoaded,
    void Function(Ad ad, LoadAdError error) onFailed,
  )
  createAd,
}) async {
  AdLoadResult<Object> failure(Object error) =>
      AdLoadResult.failure(type: type, adUnitId: unit.id, error: error);
  if (cancellationToken?.isCancelled ?? false) return failure('cancelled');

  final result = Completer<AdLoadResult<Object>>();
  var disposed = false;
  void disposeAd(Ad ad) {
    if (disposed) return;
    disposed = true;
    unawaited(ad.dispose());
  }

  final ad = createAd(
    (loaded) {
      if (disposed) return;
      if (!result.isCompleted) {
        result.complete(
          AdLoadResult.success(
            ad: loaded,
            type: type,
            adUnitId: unit.id,
            network: admobNetworkName(loaded),
          ),
        );
      } else if (onLateAdLoaded != null) {
        onLateAdLoaded(loaded, type, unit.id);
      } else {
        disposeAd(loaded);
      }
    },
    (failed, error) {
      logger.v(
        '❌ [adapter_load] failed: source=admob type=${type.name} '
        'placement=${placement.name} id=${unit.id} code=${error.code} message=${error.message}',
      );
      disposeAd(failed);
      if (!result.isCompleted) result.complete(failure(error));
    },
  );

  final timer = Timer(timeout, () {
    if (result.isCompleted) return;
    logger.v(
      '❌ [adapter_load] timeout: source=admob type=${type.name} '
      'placement=${placement.name} id=${unit.id} timeout=${timeout.inSeconds}s',
    );
    result.complete(failure(TimeoutException('${type.name} ad load timeout')));
  });
  final removeCancellationListener = cancellationToken?.addListener(() {
    if (result.isCompleted) return;
    result.complete(failure('cancelled'));
    disposeAd(ad);
  });
  try {
    await ad.load();
  } catch (error) {
    logger.v(
      '❌ [adapter_load] failed: source=admob type=${type.name} id=${unit.id} error=$error',
    );
    disposeAd(ad);
    if (!result.isCompleted) result.complete(failure(error));
  }

  return result.future.whenComplete(() {
    timer.cancel();
    removeCancellationListener?.call();
  });
}
