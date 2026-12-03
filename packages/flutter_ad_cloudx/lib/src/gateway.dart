import 'package:cloudx_flutter/cloudx.dart';

/// 可注入测试替身的 `cloudx_flutter` 原生 API 抽象网关。
abstract interface class CloudXGateway {
  /// 初始化 CloudX SDK。
  Future<CloudXInitializationResult> initialize({required String appKey});

  /// 获取原生 CloudX SDK 版本号。
  Future<String> getVersion();

  /// 设置最小日志级别。
  void setMinLogLevel(CloudXLogLevel level);

  /// 设置用户隐私授权标志。
  void setHasUserConsent(bool? value);

  /// 设置 CCPA Do-Not-Sell 标志。
  void setDoNotSell(bool? value);

  /// 打开原生 CloudX Mediation Debugger 调试面板。
  Future<bool> showMediationDebugger();

  /// 注册全局插屏广告监听器。
  void setInterstitialListener(CloudXInterstitialListener? listener);

  /// 注册全局激励视频广告监听器。
  void setRewardedListener(CloudXRewardedListener? listener);

  /// 发起插屏广告加载。
  void loadInterstitial({required String adUnitId});

  /// 发起激励视频广告加载。
  void loadRewarded({required String adUnitId});

  /// 查询插屏广告是否就绪。
  Future<bool> isInterstitialReady({required String adUnitId});

  /// 查询激励视频广告是否就绪。
  Future<bool> isRewardedReady({required String adUnitId});

  /// 展示插屏广告。
  void showInterstitial({required String adUnitId, String? placement});

  /// 展示激励视频广告。
  void showRewarded({required String adUnitId, String? placement});

  /// 销毁指定插屏广告单元实例。
  void destroyInterstitial({required String adUnitId});

  /// 销毁指定激励视频广告单元实例。
  void destroyRewarded({required String adUnitId});
}

/// 默认基于 `cloudx_flutter` 静态接口实现的原生网关（包内使用）。
class NativeCloudXGateway implements CloudXGateway {
  /// 创建默认原生网关实例。
  const NativeCloudXGateway();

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
