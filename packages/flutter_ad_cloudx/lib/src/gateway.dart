part of '../flutter_ad_cloudx.dart';

/// Injectable seam over the `cloudx_flutter` static API.
///
/// Hosts normally do not need this; it exists so the adapter's lifecycle can be
/// tested without a real SDK or platform channel.
abstract interface class CloudXGateway {
  Future<CloudXInitializationResult> initialize({required String appKey});

  Future<String> getVersion();

  void setMinLogLevel(CloudXLogLevel level);

  void setHasUserConsent(bool? value);

  void setDoNotSell(bool? value);

  Future<bool> showMediationDebugger();

  void setInterstitialListener(CloudXInterstitialListener? listener);

  void setRewardedListener(CloudXRewardedListener? listener);

  void loadInterstitial({required String adUnitId});

  void loadRewarded({required String adUnitId});

  Future<bool> isInterstitialReady({required String adUnitId});

  Future<bool> isRewardedReady({required String adUnitId});

  void showInterstitial({required String adUnitId, String? placement});

  void showRewarded({required String adUnitId, String? placement});

  void destroyInterstitial({required String adUnitId});

  void destroyRewarded({required String adUnitId});
}

class _NativeCloudXGateway implements CloudXGateway {
  const _NativeCloudXGateway();

  @override
  Future<CloudXInitializationResult> initialize({required String appKey}) =>
      CloudX.initialize(appKey: appKey);

  @override
  Future<String> getVersion() => CloudX.getVersion();

  @override
  void setMinLogLevel(CloudXLogLevel level) => CloudX.setMinLogLevel(level);

  @override
  void setHasUserConsent(bool? value) => CloudX.setHasUserConsent(value);

  @override
  void setDoNotSell(bool? value) => CloudX.setDoNotSell(value);

  @override
  Future<bool> showMediationDebugger() => CloudX.showMediationDebugger();

  @override
  void setInterstitialListener(CloudXInterstitialListener? listener) =>
      CloudX.setInterstitialListener(listener);

  @override
  void setRewardedListener(CloudXRewardedListener? listener) =>
      CloudX.setRewardedListener(listener);

  @override
  void loadInterstitial({required String adUnitId}) =>
      CloudX.loadInterstitial(adUnitId: adUnitId);

  @override
  void loadRewarded({required String adUnitId}) =>
      CloudX.loadRewarded(adUnitId: adUnitId);

  @override
  Future<bool> isInterstitialReady({required String adUnitId}) =>
      CloudX.isInterstitialReady(adUnitId: adUnitId);

  @override
  Future<bool> isRewardedReady({required String adUnitId}) =>
      CloudX.isRewardedReady(adUnitId: adUnitId);

  @override
  void showInterstitial({required String adUnitId, String? placement}) =>
      CloudX.showInterstitial(adUnitId: adUnitId, placement: placement);

  @override
  void showRewarded({required String adUnitId, String? placement}) =>
      CloudX.showRewarded(adUnitId: adUnitId, placement: placement);

  @override
  void destroyInterstitial({required String adUnitId}) =>
      CloudX.destroyInterstitial(adUnitId: adUnitId);

  @override
  void destroyRewarded({required String adUnitId}) =>
      CloudX.destroyRewarded(adUnitId: adUnitId);
}
