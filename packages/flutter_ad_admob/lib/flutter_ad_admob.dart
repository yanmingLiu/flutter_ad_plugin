/// AdMob 平台实现。
///
/// 一个平台一个文件：SDK 初始化、广告适配器和 widget 渲染都在这里，
/// 宿主只需要注册对应的 Platform 对象。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_ad_core/models.dart';
import 'package:flutter_ad_core/platform.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

export 'package:flutter_ad_core/flutter_ad_core.dart';

/// 一步注册全部 AdMob 适配器。宿主只需在 `platforms` 中放入
/// `AdmobPlatform()`，无需手工拼装 Adapter。
class AdmobPlatform implements AdPlatform {
  AdmobPlatform({this.testDeviceIds = const [], AppLogger? logger})
    : _logger = logger ?? log;

  /// Google Mobile Ads test device IDs, as reported by the SDK.
  final List<String> testDeviceIds;

  final AppLogger _logger;

  @override
  AdSource get source => AdSource.admob;

  @override
  Future<void> init() async {
    final mobileAds = MobileAds.instance;
    final ids = testDeviceIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty);
    final configuredIds = ids.toSet();
    if (configuredIds.isNotEmpty) {
      final current = await mobileAds.getRequestConfiguration();
      await mobileAds.updateRequestConfiguration(
        RequestConfiguration(
          maxAdContentRating: current.maxAdContentRating,
          // ignore: deprecated_member_use
          tagForChildDirectedTreatment: current.tagForChildDirectedTreatment,
          // ignore: deprecated_member_use
          tagForUnderAgeOfConsent: current.tagForUnderAgeOfConsent,
          ageRestrictedTreatment: current.ageRestrictedTreatment,
          testDeviceIds: {...?current.testDeviceIds, ...configuredIds}.toList(),
        ),
      );
    }

    final status = await mobileAds.initialize();
    for (final entry in status.adapterStatuses.entries) {
      _logger.d(
        '[admob] adapter=${entry.key} state=${entry.value.state.name} '
        'latency=${entry.value.latency}s description=${entry.value.description}',
      );
    }
  }

  /// Opens the Google Mobile Ads inspector for mediation diagnostics.
  ///
  /// Use this in debug builds on an AdMob test device.
  void openAdInspector({void Function(String message)? onError}) {
    MobileAds.instance.openAdInspector((error) {
      if (error != null) {
        final message =
            'code=${error.code} domain=${error.domain} '
            'message=${error.message}';
        _logger.e('[admob] inspector closed with error $message');
        onError?.call(message);
      }
    });
  }

  @override
  List<FullscreenAdAdapter> get fullscreenAdapters => [
    AdmobOpenAdapter(logger: _logger),
    AdmobInterstitialAdapter(logger: _logger),
    AdmobRewardedAdapter(logger: _logger),
    AdmobRewardedInterstitialAdapter(logger: _logger),
  ];

  @override
  List<InlineAdAdapter> get inlineAdapters => [
    AdmobNativeAdapter(logger: _logger),
    AdmobBannerAdapter(logger: _logger),
  ];

  @override
  Widget? bannerWidget(Object ad) {
    if (ad is BannerAd) {
      return SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      );
    }
    return null;
  }

  @override
  Widget? nativeWidget(Object ad, {double height = 280, bool expand = false}) {
    if (ad is NativeAd) {
      return NativeAdView(ad: ad, height: height, expand: expand);
    }
    return null;
  }

  @override
  void dispose() {}
}

/// Helper: extract the network name from an ad response.
String? _networkName(Ad ad) =>
    ad.responseInfo?.loadedAdapterResponseInfo?.adSourceName;

/// AdMob 全屏广告适配器基类。
///
/// Uses [CommonLoaderMixin] to eliminate duplicated Completer+Timer boilerplate.
/// Emits [AdRawCallback] via [onCallback] instead of calling [AdEventReporter].
abstract class _AdmobFullscreenAdapter<TAd extends AdWithoutView>
    with CommonLoaderMixin<TAd>
    implements FullscreenAdAdapter {
  _AdmobFullscreenAdapter({AppLogger? logger}) : _logger = logger ?? log;

  final AppLogger _logger;

  @override
  AdSource get source => AdSource.admob;

  String get _loadTimeoutName;

  Future<void> _loadSdkAd({
    required String adUnitId,
    required void Function(TAd ad) onLoaded,
    required void Function(LoadAdError error) onFailed,
  });

  void _setFullScreenContentCallback(
    TAd ad,
    FullScreenContentCallback<TAd> callback,
  );

  Future<void> _showSdkAd(
    TAd ad,
    void Function(int amount, String? label) onRewarded,
  );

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
    return loadWithCompleter(
      unit: unit,
      timeout: timeout,
      loadTimeoutLabel: _loadTimeoutName,
      sourceName: source.name,
      typeName: type.name,
      cancellationToken: cancellationToken,
      logger: _logger,
      networkOf: _networkName,
      onLateAdLoaded: (ad) {
        if (onLateAdLoaded != null) {
          onLateAdLoaded(ad, type, unit.id);
        } else {
          ad.dispose();
        }
      },
      startLoad: (onLoaded, onFailed) async {
        await _loadSdkAd(
          adUnitId: unit.id,
          onLoaded: onLoaded,
          onFailed: onFailed,
        );
      },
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
    final fullscreenAd = ad as TAd;
    final completer = Completer<AdShowResult>();

    fullscreenAd.onPaidEvent = (ad, valueMicros, precision, currencyCode) {
      onCallback?.call(
        AdPaidCallback(
          ad,
          valueMicros,
          currencyCode,
          _networkName(fullscreenAd),
        ),
      );
    };

    _setFullScreenContentCallback(
      fullscreenAd,
      FullScreenContentCallback<TAd>(
        onAdShowedFullScreenContent: (ad) {
          onAdShowed?.call();
          onCallback?.call(AdShowedCallback(ad, _networkName(ad)));
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          ad.dispose();
          if (!completer.isCompleted) {
            completer.complete(
              AdShowResult.failure(error: error, errorReason: error.message),
            );
          }
          onCallback?.call(
            AdShowFailedCallback(
              ad,
              error.code,
              error.message,
              _networkName(ad),
            ),
          );
        },
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          onClosed?.call();
          if (!completer.isCompleted) {
            completer.complete(AdShowResult.success());
          }
          onCallback?.call(AdClosedCallback(ad, _networkName(ad)));
        },
        onAdClicked: (ad) {
          onCallback?.call(AdClickedCallback(ad, _networkName(ad)));
        },
      ),
    );

    try {
      await _showSdkAd(fullscreenAd, (amount, label) {
        onCallback?.call(
          AdRewardedCallback(
            fullscreenAd,
            amount,
            label,
            _networkName(fullscreenAd),
          ),
        );
      });
    } catch (e) {
      unawaited(fullscreenAd.dispose());
      if (!completer.isCompleted) {
        completer.complete(
          AdShowResult.failure(error: e, errorReason: e.toString()),
        );
      }
      onCallback?.call(
        AdShowFailedCallback(fullscreenAd, null, e.toString(), null),
      );
    }

    return completer.future;
  }

  @override
  void dispose(Object ad) => (ad as TAd).dispose();
}

/// AdMob 开屏广告适配器。
class AdmobOpenAdapter extends _AdmobFullscreenAdapter<AppOpenAd> {
  AdmobOpenAdapter({super.logger});

  @override
  AdType get type => AdType.open;

  @override
  String get _loadTimeoutName => 'open';

  @override
  Future<void> _loadSdkAd({
    required String adUnitId,
    required void Function(AppOpenAd ad) onLoaded,
    required void Function(LoadAdError error) onFailed,
  }) {
    return AppOpenAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: onLoaded,
        onAdFailedToLoad: onFailed,
      ),
    );
  }

  @override
  void _setFullScreenContentCallback(
    AppOpenAd ad,
    FullScreenContentCallback<AppOpenAd> callback,
  ) => ad.fullScreenContentCallback = callback;

  @override
  Future<void> _showSdkAd(
    AppOpenAd ad,
    void Function(int, String?) onRewarded,
  ) => ad.show();
}

/// AdMob 插屏广告适配器。
class AdmobInterstitialAdapter extends _AdmobFullscreenAdapter<InterstitialAd> {
  AdmobInterstitialAdapter({super.logger});

  @override
  AdType get type => AdType.interstitial;

  @override
  String get _loadTimeoutName => 'interstitial';

  @override
  Future<void> _loadSdkAd({
    required String adUnitId,
    required void Function(InterstitialAd ad) onLoaded,
    required void Function(LoadAdError error) onFailed,
  }) {
    return InterstitialAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: onLoaded,
        onAdFailedToLoad: onFailed,
      ),
    );
  }

  @override
  void _setFullScreenContentCallback(
    InterstitialAd ad,
    FullScreenContentCallback<InterstitialAd> callback,
  ) => ad.fullScreenContentCallback = callback;

  @override
  Future<void> _showSdkAd(
    InterstitialAd ad,
    void Function(int, String?) onRewarded,
  ) => ad.show();
}

/// AdMob 激励广告适配器。
class AdmobRewardedAdapter extends _AdmobFullscreenAdapter<RewardedAd> {
  AdmobRewardedAdapter({super.logger});

  @override
  AdType get type => AdType.rewarded;

  @override
  String get _loadTimeoutName => 'rewarded';

  @override
  Future<void> _loadSdkAd({
    required String adUnitId,
    required void Function(RewardedAd ad) onLoaded,
    required void Function(LoadAdError error) onFailed,
  }) {
    return RewardedAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: onLoaded,
        onAdFailedToLoad: onFailed,
      ),
    );
  }

  @override
  void _setFullScreenContentCallback(
    RewardedAd ad,
    FullScreenContentCallback<RewardedAd> callback,
  ) => ad.fullScreenContentCallback = callback;

  @override
  Future<void> _showSdkAd(
    RewardedAd ad,
    void Function(int, String?) onRewarded,
  ) {
    return ad.show(
      onUserEarnedReward: (ad, item) {
        onRewarded(item.amount.toInt(), item.type);
      },
    );
  }
}

/// AdMob 插页式激励广告适配器。
class AdmobRewardedInterstitialAdapter
    extends _AdmobFullscreenAdapter<RewardedInterstitialAd> {
  AdmobRewardedInterstitialAdapter({super.logger});

  @override
  AdType get type => AdType.rewardedInterstitial;

  @override
  String get _loadTimeoutName => 'rewarded_interstitial';

  @override
  Future<void> _loadSdkAd({
    required String adUnitId,
    required void Function(RewardedInterstitialAd ad) onLoaded,
    required void Function(LoadAdError error) onFailed,
  }) {
    return RewardedInterstitialAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
        onAdLoaded: onLoaded,
        onAdFailedToLoad: onFailed,
      ),
    );
  }

  @override
  void _setFullScreenContentCallback(
    RewardedInterstitialAd ad,
    FullScreenContentCallback<RewardedInterstitialAd> callback,
  ) => ad.fullScreenContentCallback = callback;

  @override
  Future<void> _showSdkAd(
    RewardedInterstitialAd ad,
    void Function(int, String?) onRewarded,
  ) {
    return ad.show(
      onUserEarnedReward: (ad, item) {
        onRewarded(item.amount.toInt(), item.type);
      },
    );
  }
}

/// AdMob 原生广告适配器
///
/// No longer maintains static attribution maps. Attribution is managed by
/// the engine's [AdCacheService]. Emits [AdRawCallback] via [onCallback].
class AdmobNativeAdapter implements InlineAdAdapter, FullscreenAdPresenter {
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
              onCallback?.call(AdClickedCallback(ad, _networkName(ad))),
          onAdImpression: (ad) =>
              onCallback?.call(AdImpressionCallback(ad, _networkName(ad))),
          onPaidEvent: (ad, valueMicros, precision, currencyCode) {
            onCallback?.call(
              AdPaidCallback(ad, valueMicros, currencyCode, _networkName(ad)),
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
    onCallback?.call(AdShowedCallback(ad, _networkName(ad)));
    onAdShowed?.call();
    await closed;
    await route.completed;
    final network = _networkName(ad);
    await ad.dispose();
    onCallback?.call(AdClosedCallback(ad, network));
    onClosed?.call();
    return AdShowResult.success();
  }

  @override
  void dispose(Object ad) {
    if (ad is NativeAd) {
      ad.dispose();
    }
  }
}

/// AdMob Banner 广告适配器。
///
/// Banner ads are inline widgets rendered via [AdWidget].
/// No longer maintains static attribution maps.
class AdmobBannerAdapter implements InlineAdAdapter {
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
              onCallback?.call(AdClickedCallback(ad, _networkName(ad))),
          onAdImpression: (ad) =>
              onCallback?.call(AdImpressionCallback(ad, _networkName(ad))),
          onPaidEvent: (ad, valueMicros, precision, currencyCode) {
            onCallback?.call(
              AdPaidCallback(ad, valueMicros, currencyCode, _networkName(ad)),
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose(Object ad) {
    if (ad is BannerAd) {
      ad.dispose();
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
            network: _networkName(loaded),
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

class NativeAdView extends StatelessWidget {
  const NativeAdView({
    super.key,
    required this.ad,
    this.height = 280,
    this.expand = false,
  });

  /// 原始广告对象（AdMob NativeAd 或其他平台的广告对象）
  final Object ad;
  final double? height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    if (ad is NativeAd) {
      final adWidget = AdWidget(ad: ad as NativeAd);
      if (expand) {
        return SizedBox.expand(child: adWidget);
      }
      return SizedBox(height: height, child: adWidget);
    }

    // 如果将来有其他平台，在这里继续扩展 else if (ad is MaxNativeAd) ...

    return const SizedBox.shrink();
  }
}
