import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admob_platform.dart';

/// AdMob 全屏广告适配器基类，基于 [CommonLoaderMixin] 封装超时与取消逻辑。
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
      networkOf: admobNetworkName,
      onLateAdLoaded: (ad) {
        if (onLateAdLoaded != null) {
          onLateAdLoaded(ad, type, unit.id);
        } else {
          unawaited(ad.dispose());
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
          admobNetworkName(fullscreenAd),
        ),
      );
    };

    _setFullScreenContentCallback(
      fullscreenAd,
      FullScreenContentCallback<TAd>(
        onAdShowedFullScreenContent: (ad) {
          onAdShowed?.call();
          onCallback?.call(AdShowedCallback(ad, admobNetworkName(ad)));
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          unawaited(ad.dispose());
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
              admobNetworkName(ad),
            ),
          );
        },
        onAdDismissedFullScreenContent: (ad) {
          unawaited(ad.dispose());
          onClosed?.call();
          if (!completer.isCompleted) {
            completer.complete(AdShowResult.success());
          }
          onCallback?.call(AdClosedCallback(ad, admobNetworkName(ad)));
        },
        onAdClicked: (ad) {
          onCallback?.call(AdClickedCallback(ad, admobNetworkName(ad)));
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
            admobNetworkName(fullscreenAd),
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
  void dispose(Object ad) => unawaited((ad as TAd).dispose());
}

/// AdMob 开屏广告适配器。
class AdmobOpenAdapter extends _AdmobFullscreenAdapter<AppOpenAd> {
  /// 创建 AdMob 开屏广告适配器。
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
  /// 创建 AdMob 插屏广告适配器。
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

/// AdMob 激励视频广告适配器。
class AdmobRewardedAdapter extends _AdmobFullscreenAdapter<RewardedAd> {
  /// 创建 AdMob 激励视频广告适配器。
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

/// AdMob 激励插屏广告适配器。
class AdmobRewardedInterstitialAdapter
    extends _AdmobFullscreenAdapter<RewardedInterstitialAd> {
  /// 创建 AdMob 激励插屏广告适配器。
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
