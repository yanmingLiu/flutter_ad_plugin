import 'package:flutter/widgets.dart';

import '../models/ad_config.dart';
import '../models/ad_identifiers.dart';
import '../models/ad_results.dart';
import 'cancellation_token.dart';

/// 广告 SDK 适配器的公共契约。
///
/// 适配器只负责管理底层 SDK 对象并转换 SDK 生命周期回调；广告位选择、
/// 缓存、超时策略、归因和事件上报由核心引擎统一负责。
abstract interface class AdAdapter {
  /// 所属聚合平台。
  AdSource get source;

  /// 支持的广告形式。
  AdType get type;

  /// 释放此前由该适配器返回缓存的 SDK 对象或句柄。
  void dispose(Object ad);
}

/// 全屏广告适配器接口（`load -> ready -> show -> closed/failed`）。
///
/// 实现方必须保证 `show()` 在 SDK 回调关闭或展示失败之前保持挂起状态。
abstract interface class FullscreenAdAdapter implements FullscreenAdPresenter {
  /// 加载一条广告并返回就绪的 SDK 对象或句柄。
  Future<AdLoadResult<Object>> load({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback callback)? onCallback,
    void Function(Object ad, AdType type, String adUnitId)? onLateAdLoaded,
  });
}

/// 具备全屏展示能力的适配器接口（含全屏原生路由渲染场景）。
abstract interface class FullscreenAdPresenter implements AdAdapter {
  /// 展示已就绪的广告对象或句柄。
  Future<AdShowResult> show({
    required PlacementType placement,
    BuildContext? context,
    required String eventName,
    required Object ad,
    VoidCallback? onAdShowed,
    VoidCallback? onClosed,
    int closePassThroughPercent = 0,
    void Function(AdRawCallback callback)? onCallback,
  });
}

/// 内嵌广告适配器接口（`prepare -> 挂载 Widget -> 加载/渲染 -> 销毁`）。
///
/// 部分 SDK（如 MAX Native）需要等到绑定 Widget 挂载后才发起真实网络请求，
/// 因此与全屏广告契约区分开：适配器返回可挂载句柄，核心层交由 [AdPlatform]
/// 渲染对应视图组件。
abstract interface class InlineAdAdapter implements AdAdapter {
  /// 预准备一个可供后续挂载 Widget 的内嵌广告句柄或广告对象。
  Future<AdLoadResult<Object>> prepare({
    required PlacementType placement,
    required AdUnitConfig unit,
    required Duration timeout,
    required String eventName,
    bool renderAsFullscreen = false,
    CancellationToken? cancellationToken,
    void Function(AdRawCallback callback)? onCallback,
    void Function(Object ad, AdType type, String adUnitId)? onLateAdLoaded,
  });
}

/// 适配器上报给核心引擎的原始生命周期回调基类。
sealed class AdRawCallback {
  /// 产生该回调的广告对象或句柄。
  final Object ad;

  const AdRawCallback(this.ad);
}

/// 广告曝光回调。
class AdImpressionCallback extends AdRawCallback {
  /// 实际填充的三方广告网络名称。
  final String? network;

  const AdImpressionCallback(super.ad, this.network);
}

/// 广告收益回传回调。
class AdPaidCallback extends AdRawCallback {
  /// 收益金额（单位 micros）。
  final double valueMicros;

  /// 货币代码。
  final String currencyCode;

  /// 实际填充的三方广告网络名称。
  final String? network;

  /// 加载阶段预估收益（单位 micros）。
  final double? estimatedRevenue;

  const AdPaidCallback(
    super.ad,
    this.valueMicros,
    this.currencyCode,
    this.network, {
    this.estimatedRevenue,
  });
}

/// 广告点击回调。
class AdClickedCallback extends AdRawCallback {
  /// 实际填充的三方广告网络名称。
  final String? network;

  const AdClickedCallback(super.ad, this.network);
}

/// 广告关闭回调。
class AdClosedCallback extends AdRawCallback {
  /// 实际填充的三方广告网络名称。
  final String? network;

  const AdClosedCallback(super.ad, this.network);
}

/// 激励视频发奖回调。
class AdRewardedCallback extends AdRawCallback {
  /// 奖励数量。
  final int amount;

  /// 奖励类型名称。
  final String? label;

  /// 实际填充的三方广告网络名称。
  final String? network;

  const AdRewardedCallback(super.ad, this.amount, this.label, this.network);
}

/// 全屏广告展示成功回调。
class AdShowedCallback extends AdRawCallback {
  /// 实际填充的三方广告网络名称。
  final String? network;

  const AdShowedCallback(super.ad, this.network);
}

/// 全屏广告展示失败回调。
class AdShowFailedCallback extends AdRawCallback {
  /// 错误码。
  final int? errorCode;

  /// 错误描述信息。
  final String? errorMessage;

  /// 实际填充的三方广告网络名称。
  final String? network;

  const AdShowFailedCallback(
    super.ad,
    this.errorCode,
    this.errorMessage,
    this.network,
  );
}
