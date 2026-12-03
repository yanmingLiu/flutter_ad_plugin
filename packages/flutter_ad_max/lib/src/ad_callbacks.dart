import 'dart:async';

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ad_core/flutter_ad_core.dart';

/// MAX 生命周期原始回调签名。
typedef MaxAdCallback = void Function(AdRawCallback callback);

/// 从 [AdUnitConfig.options] 读取的 MAX 全屏广告附加参数。
class MaxFullscreenOptions {
  /// 创建全屏参数。
  const MaxFullscreenOptions({this.placement, this.customData});

  /// MAX 后台配置的子场景名。
  final String? placement;

  /// MAX 自定义透传数据。
  final String? customData;

  /// 从广告单元配置解析全屏参数。
  factory MaxFullscreenOptions.fromUnit(AdUnitConfig unit) {
    return MaxFullscreenOptions(
      placement: maxStringOption(unit.options, 'placement'),
      customData: maxStringOption(unit.options, 'custom_data'),
    );
  }
}

/// 从 [AdUnitConfig.options] 读取的 MAX 内嵌广告附加参数。
class MaxInlineOptions {
  /// 创建内嵌参数。
  const MaxInlineOptions({
    required this.adFormat,
    this.placement,
    this.customData,
    this.extraParameters,
    this.localExtraParameters,
    this.isAdaptive = true,
    this.autoRefresh = true,
    this.width,
    this.height,
  });

  /// 横幅格式（Banner 或 MREC）。
  final AdFormat adFormat;

  /// MAX 子场景名。
  final String? placement;

  /// MAX 自定义透传数据。
  final String? customData;

  /// 字符串额外参数。
  final Map<String, String?>? extraParameters;

  /// 本地额外参数。
  final Map<String, dynamic>? localExtraParameters;

  /// 是否启用自适应横幅。
  final bool isAdaptive;

  /// 是否启用自动刷新。
  final bool autoRefresh;

  /// 固定渲染宽度（可选）。
  final double? width;

  /// 固定渲染高度（可选）。
  final double? height;

  /// 从广告单元配置解析内嵌参数。
  factory MaxInlineOptions.fromUnit(AdUnitConfig unit) {
    final rawFormat = maxStringOption(unit.options, 'ad_format');
    return MaxInlineOptions(
      adFormat: rawFormat?.toLowerCase() == AdFormat.mrec.value
          ? AdFormat.mrec
          : AdFormat.banner,
      placement: maxStringOption(unit.options, 'placement'),
      customData: maxStringOption(unit.options, 'custom_data'),
      extraParameters: _stringMapOption(unit.options, 'extra_parameters'),
      localExtraParameters: _dynamicMapOption(
        unit.options,
        'local_extra_parameters',
      ),
      isAdaptive: maxBoolOption(
        unit.options,
        'is_adaptive',
        defaultValue: true,
      ),
      autoRefresh: maxBoolOption(
        unit.options,
        'auto_refresh',
        defaultValue: true,
      ),
      width: maxDoubleOption(unit.options, 'width'),
      height: maxDoubleOption(unit.options, 'height'),
    );
  }
}

/// MAX 全屏广告加载后返回并缓存的稳定句柄。
///
/// MAX 全屏全局监听只携带 `adUnitId`，因此由本句柄承载当次请求归属与生命周期回调。
class MaxFullscreenHandle {
  /// 创建全屏广告句柄。
  MaxFullscreenHandle({
    required this.type,
    required this.adUnitId,
    required this.placement,
    required this.customData,
  });

  /// 广告形式。
  final AdType type;

  /// MAX 广告单元 ID。
  final String adUnitId;

  /// 子场景名。
  final String? placement;

  /// 自定义透传数据。
  final String? customData;

  /// 加载完成时上报的预估收益（micros）。
  double? estimatedRevenue;

  /// 最近一次关联的底层 MAX 广告数据。
  MaxAd? lastAd;

  /// 核心引擎注入的原始回调转发器。
  MaxAdCallback? onCallback;

  /// 加载成功回调。
  void Function(MaxAd ad)? onLoaded;

  /// 加载失败回调。
  void Function(MaxError error)? onLoadFailed;

  /// 展示成功回调。
  void Function(MaxAd ad)? onDisplayed;

  /// 展示失败回调。
  void Function(MaxAd ad, MaxError error)? onDisplayFailed;

  /// 展示关闭回调。
  void Function(MaxAd ad)? onHidden;

  /// 激励奖励回调。
  void Function(MaxReward reward)? onRewarded;

  /// 前后台恢复兜底关闭触发器（包内使用）。
  VoidCallback? recoverDismissedShow;

  /// 展示期间句柄被销毁时的结算触发器（包内使用）。
  VoidCallback? onShowDisposed;

  /// 是否已向业务侧结算、正等待原生关闭/失败事件排空（包内使用）。
  bool awaitingShowTermination = false;

  /// 是否已加载就绪。
  bool ready = false;

  /// 是否已加载失败。
  bool loadFailed = false;

  /// 句柄是否已销毁。
  bool disposed = false;

  /// 派发加载成功事件（保证单次加载幂等）。
  void emitLoaded(MaxAd ad) {
    if (disposed || ready) return;
    loadFailed = false;
    lastAd = ad;
    estimatedRevenue = _maxRevenueMicros(ad.revenue);
    ready = true;
    onLoaded?.call(ad);
  }

  /// 派发加载失败事件。
  void emitLoadFailed(MaxError error) {
    if (disposed || loadFailed) return;
    loadFailed = true;
    ready = false;
    onLoadFailed?.call(error);
  }

  /// 派发展示成功事件。
  void emitDisplayed(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onDisplayed?.call(ad);
  }

  /// 派发展示失败事件。
  void emitDisplayFailed(MaxAd ad, MaxError error) {
    if (disposed) return;
    ready = false;
    lastAd = ad;
    onDisplayFailed?.call(ad, error);
  }

  /// 派发关闭事件。
  void emitHidden(MaxAd ad) {
    if (disposed) return;
    ready = false;
    lastAd = ad;
    onHidden?.call(ad);
  }

  /// 派发激励奖励事件。
  void emitRewarded(MaxReward reward) {
    if (disposed) return;
    onRewarded?.call(reward);
  }

  /// 派发收益事件，自动过滤负数或非有限数值。
  void emitPaid(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    final revenueMicros = _maxRevenueMicros(ad.revenue);
    if (revenueMicros == null) return;
    onCallback?.call(
      AdPaidCallback(
        this,
        revenueMicros,
        'USD',
        ad.networkName,
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  /// 派发点击事件。
  void emitClicked(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onCallback?.call(AdClickedCallback(this, ad.networkName));
  }

  /// 释放句柄及所有挂接回调；若展示正在等待中，同步触发销毁结算保护。
  void dispose() {
    if (disposed) return;
    disposed = true;
    final pendingShowDisposed = onShowDisposed;
    onShowDisposed = null;
    ready = false;
    loadFailed = false;
    lastAd = null;
    onCallback = null;
    onLoaded = null;
    onLoadFailed = null;
    onDisplayed = null;
    recoverDismissedShow = null;
    awaitingShowTermination = false;
    onDisplayFailed = null;
    onHidden = null;
    onRewarded = null;
    pendingShowDisposed?.call();
  }
}

/// MAX 横幅广告句柄。
class MaxBannerHandle {
  /// 创建横幅广告句柄。
  MaxBannerHandle({
    required this.adUnitId,
    required this.adFormat,
    required this.isAdaptive,
    required this.autoRefresh,
    required this.placement,
    required this.customData,
    required this.extraParameters,
    required this.localExtraParameters,
    required this.width,
    required this.height,
  });

  /// 广告单元 ID。
  final String adUnitId;

  /// 横幅格式。
  final AdFormat adFormat;

  /// 是否自适应尺寸。
  final bool isAdaptive;

  /// 是否自动刷新。
  final bool autoRefresh;

  /// 子场景名。
  final String? placement;

  /// 自定义透传数据。
  final String? customData;

  /// 额外参数。
  final Map<String, String?>? extraParameters;

  /// 本地额外参数。
  final Map<String, dynamic>? localExtraParameters;

  /// 固定宽度。
  final double? width;

  /// 固定高度。
  final double? height;

  final Map<AdViewId, void Function()> _earlyCallbacks = {};

  /// 原生预加载返回的视图 ID。
  AdViewId? adViewId;

  /// 预估收益（micros）。
  double? estimatedRevenue;

  /// 最近一次底层广告数据。
  MaxAd? lastAd;

  /// 生命周期回调转发器。
  MaxAdCallback? onCallback;

  /// 加载成功回调。
  void Function(MaxAd ad)? onLoaded;

  /// 加载失败回调。
  void Function(MaxError error)? onLoadFailed;

  /// 是否已加载完成。
  bool loaded = false;

  /// 是否已加载失败。
  bool failed = false;

  /// 是否已销毁。
  bool disposed = false;

  /// 记录在 `adViewId` 尚未返回前提前到达的原生回调。
  void queueEarlyCallback(AdViewId id, void Function() callback) {
    _earlyCallbacks.putIfAbsent(id, () => callback);
  }

  /// 执行并清理绑定后对应的早期回调。
  void flushEarlyCallback(AdViewId id) {
    final callback = _earlyCallbacks[id];
    _earlyCallbacks.clear();
    callback?.call();
  }

  /// 清空尚未消费的早期回调。
  void clearEarlyCallbacks() => _earlyCallbacks.clear();

  /// 派发加载成功事件。
  void emitLoaded(MaxAd ad) {
    if (disposed || loaded) return;
    loaded = true;
    failed = false;
    lastAd = ad;
    estimatedRevenue = _maxRevenueMicros(ad.revenue);
    onLoaded?.call(ad);
  }

  /// 派发加载失败事件。
  void emitLoadFailed(MaxError error) {
    if (disposed || loaded || failed) return;
    failed = true;
    onLoadFailed?.call(error);
  }

  /// 派发收益事件。
  void emitPaid(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    final revenueMicros = _maxRevenueMicros(ad.revenue);
    if (revenueMicros == null) return;
    onCallback?.call(
      AdPaidCallback(
        this,
        revenueMicros,
        'USD',
        ad.networkName,
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  /// 派发点击事件。
  void emitClicked(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onCallback?.call(AdClickedCallback(this, ad.networkName));
  }

  /// 释放原生视图并清理句柄。
  void dispose() {
    if (disposed) return;
    disposed = true;
    _earlyCallbacks.clear();
    final adViewId = this.adViewId;
    if (adViewId != null) {
      unawaited(AppLovinMAX.destroyWidgetAdView(adViewId));
    }
    loaded = false;
    failed = false;
    lastAd = null;
    onCallback = null;
    onLoaded = null;
    onLoadFailed = null;
  }
}

/// MAX 原生信息流句柄。
///
/// MAX 没有独立于 Widget 的无头原生加载 API，真实请求需等 `MaxNativeView`
/// 挂载后由 `MaxNativeAdViewController` 发起，因此实际加载状态在视图回调中上报。
class MaxNativeHandle {
  /// 创建原生广告句柄。
  MaxNativeHandle({
    required this.adUnitId,
    required this.controller,
    required this.placement,
    required this.customData,
    required this.extraParameters,
    required this.localExtraParameters,
  });

  /// 广告单元 ID。
  final String adUnitId;

  /// 原生广告视图控制器。
  final MaxNativeAdViewController controller;

  /// 子场景名。
  final String? placement;

  /// 自定义透传数据。
  final String? customData;

  /// 额外参数。
  final Map<String, String?>? extraParameters;

  /// 本地额外参数。
  final Map<String, dynamic>? localExtraParameters;

  /// 生命周期回调转发器。
  MaxAdCallback? onCallback;

  /// 加载成功回调。
  void Function(MaxAd ad)? onLoaded;

  /// 加载失败回调。
  void Function(MaxError error)? onLoadFailed;

  /// 预估收益（micros）。
  double? estimatedRevenue;

  /// 最近一次底层广告数据。
  MaxAd? lastAd;

  /// 是否已加载成功。
  bool loaded = false;

  /// 是否已加载失败。
  bool failed = false;

  /// 是否已销毁。
  bool disposed = false;

  /// 派发加载成功事件。
  void emitLoaded(MaxAd ad) {
    if (disposed || loaded) return;
    failed = false;
    loaded = true;
    lastAd = ad;
    estimatedRevenue = _maxRevenueMicros(ad.revenue);
    onLoaded?.call(ad);
  }

  /// 派发加载失败事件。
  void emitLoadFailed(MaxError error) {
    if (disposed || failed) return;
    failed = true;
    loaded = false;
    onLoadFailed?.call(error);
  }

  /// 派发收益事件。
  void emitPaid(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    final revenueMicros = _maxRevenueMicros(ad.revenue);
    if (revenueMicros == null) return;
    onCallback?.call(
      AdPaidCallback(
        this,
        revenueMicros,
        'USD',
        ad.networkName,
        estimatedRevenue: estimatedRevenue,
      ),
    );
  }

  /// 派发点击事件。
  void emitClicked(MaxAd ad) {
    if (disposed) return;
    lastAd = ad;
    onCallback?.call(AdClickedCallback(this, ad.networkName));
  }

  /// 释放控制器与句柄。
  void dispose() {
    if (disposed) return;
    disposed = true;
    loaded = false;
    failed = false;
    lastAd = null;
    onCallback = null;
    onLoaded = null;
    onLoadFailed = null;
    controller.dispose();
  }
}

double? _maxRevenueMicros(double revenue) {
  if (!revenue.isFinite || revenue < 0) return null;
  return revenue * 1000000;
}

/// 读取字符串配置项。
String? maxStringOption(Map<String, Object?> options, String key) {
  final value = options[key];
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }
  return null;
}

/// 读取布尔配置项。
bool maxBoolOption(
  Map<String, Object?> options,
  String key, {
  required bool defaultValue,
}) {
  final value = options[key];
  return value is bool ? value : defaultValue;
}

/// 读取浮点数值配置项。
double? maxDoubleOption(Map<String, Object?> options, String key) {
  final value = options[key];
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

Map<String, String?>? _stringMapOption(
  Map<String, Object?> options,
  String key,
) {
  final raw = options[key];
  if (raw is! Map) return null;
  return <String, String?>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key as String: entry.value?.toString(),
  };
}

Map<String, dynamic>? _dynamicMapOption(
  Map<String, Object?> options,
  String key,
) {
  final raw = options[key];
  if (raw is! Map) return null;
  return <String, dynamic>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key as String: entry.value,
  };
}

/// 持有 MAX 进程级全局监听器，并通过 [MaxRequestRegistry] 将事件精确路由到各句柄。
class MaxEventHub {
  /// 创建 MAX 事件中心。
  MaxEventHub({AppLogger? logger}) : _logger = logger ?? log;

  final AppLogger _logger;
  final MaxRequestRegistry _registry = MaxRequestRegistry();
  bool _installed = false;
  bool _disposed = false;

  /// 注册全屏与 Widget 预加载全局监听（幂等）。
  void install() {
    if (_installed || _disposed) return;
    _installed = true;

    AppLovinMAX.setInterstitialListener(
      InterstitialListener(
        onAdLoadedCallback: (ad) => _loaded(AdType.interstitial, ad),
        onAdLoadFailedCallback: (adUnitId, error) =>
            _loadFailed(AdType.interstitial, adUnitId, error),
        onAdDisplayedCallback: (ad) => _displayed(AdType.interstitial, ad),
        onAdDisplayFailedCallback: (ad, error) =>
            _displayFailed(AdType.interstitial, ad, error),
        onAdClickedCallback: (ad) => _clicked(AdType.interstitial, ad),
        onAdHiddenCallback: (ad) => _hidden(AdType.interstitial, ad),
        onAdRevenuePaidCallback: (ad) => _paid(AdType.interstitial, ad),
      ),
    );

    AppLovinMAX.setRewardedAdListener(
      RewardedAdListener(
        onAdLoadedCallback: (ad) => _loaded(AdType.rewarded, ad),
        onAdLoadFailedCallback: (adUnitId, error) =>
            _loadFailed(AdType.rewarded, adUnitId, error),
        onAdDisplayedCallback: (ad) => _displayed(AdType.rewarded, ad),
        onAdDisplayFailedCallback: (ad, error) =>
            _displayFailed(AdType.rewarded, ad, error),
        onAdClickedCallback: (ad) => _clicked(AdType.rewarded, ad),
        onAdHiddenCallback: (ad) => _hidden(AdType.rewarded, ad),
        onAdRevenuePaidCallback: (ad) => _paid(AdType.rewarded, ad),
        onAdReceivedRewardCallback: (ad, reward) =>
            _rewarded(AdType.rewarded, ad, reward),
      ),
    );

    AppLovinMAX.setAppOpenAdListener(
      AppOpenAdListener(
        onAdLoadedCallback: (ad) => _loaded(AdType.open, ad),
        onAdLoadFailedCallback: (adUnitId, error) =>
            _loadFailed(AdType.open, adUnitId, error),
        onAdDisplayedCallback: (ad) => _displayed(AdType.open, ad),
        onAdDisplayFailedCallback: (ad, error) =>
            _displayFailed(AdType.open, ad, error),
        onAdClickedCallback: (ad) => _clicked(AdType.open, ad),
        onAdHiddenCallback: (ad) => _hidden(AdType.open, ad),
        onAdRevenuePaidCallback: (ad) => _paid(AdType.open, ad),
      ),
    );

    AppLovinMAX.setWidgetAdViewAdListener(
      WidgetAdViewAdListener(
        onAdLoadedCallback: _registry.onBannerLoaded,
        onAdLoadFailedCallback: _registry.onBannerLoadFailed,
      ),
    );

    _logger.v('✅ [max] global listeners installed');
  }

  /// 当应用恢复前台且确认广告已退出、但 SDK 尚未回调关闭时，主动结算展示会话。
  bool recoverDismissedShow(AdType type, String adUnitId) {
    final recover = _registry
        .fullscreenFor(type, adUnitId)
        ?.recoverDismissedShow;
    if (recover == null) return false;
    recover();
    return true;
  }

  /// 获取请求句柄注册表。
  MaxRequestRegistry get registry => _registry;

  /// 注销全部全局监听并释放现存句柄。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    AppLovinMAX.setInterstitialListener(null);
    AppLovinMAX.setRewardedAdListener(null);
    AppLovinMAX.setAppOpenAdListener(null);
    AppLovinMAX.setWidgetAdViewAdListener(null);
    _registry.dispose();
    _logger.v('🧹 [max] global listeners disposed');
  }

  void _loaded(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitLoaded(ad);
  }

  void _loadFailed(AdType type, String adUnitId, MaxError error) {
    final handle = _registry.fullscreenFor(type, adUnitId);
    if (handle == null) return;
    _registry.unregisterFullscreen(handle);
    handle.emitLoadFailed(error);
  }

  void _displayed(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitDisplayed(ad);
  }

  void _displayFailed(AdType type, MaxAd ad, MaxError error) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitDisplayFailed(ad, error);
  }

  void _hidden(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitHidden(ad);
  }

  void _clicked(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitClicked(ad);
  }

  void _paid(AdType type, MaxAd ad) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitPaid(ad);
  }

  void _rewarded(AdType type, MaxAd ad, MaxReward reward) {
    _registry.fullscreenFor(type, ad.adUnitId)?.emitRewarded(reward);
  }
}

/// 维护 MAX 单元 ID / 视图 ID 与平台句柄之间的归属映射。
class MaxRequestRegistry {
  final Map<String, MaxFullscreenHandle> _fullscreen = {};
  final Map<AdViewId, MaxBannerHandle> _bannersById = {};
  final Map<String, MaxBannerHandle> _bannersByKey = {};
  bool _disposed = false;

  /// 占用指定 `(type, adUnitId)` 的全屏归属槽位；已被其他句柄占用时返回 `false`。
  bool registerFullscreen(MaxFullscreenHandle handle) {
    if (_disposed) return false;
    final key = _fullscreenKey(handle.type, handle.adUnitId);
    final owner = _fullscreen[key];
    if (owner != null && !identical(owner, handle)) return false;
    _fullscreen[key] = handle;
    return true;
  }

  /// 查询当前占位的全屏句柄。
  MaxFullscreenHandle? fullscreenFor(AdType type, String adUnitId) =>
      _fullscreen[_fullscreenKey(type, adUnitId)];

  /// 释放指定全屏句柄对单元的占用（仅当归属一致时移除）。
  void unregisterFullscreen(MaxFullscreenHandle handle) {
    final key = _fullscreenKey(handle.type, handle.adUnitId);
    if (identical(_fullscreen[key], handle)) {
      _fullscreen.remove(key);
    }
  }

  /// 登记待预加载的横幅句柄。
  bool registerBanner(MaxBannerHandle handle) {
    if (_disposed) return false;
    final key = _bannerKey(handle.adUnitId, handle.adFormat.value);
    final owner = _bannersByKey[key];
    if (owner != null && !identical(owner, handle)) return false;
    _bannersByKey[key] = handle;
    return true;
  }

  /// 将异步返回的表层 `adViewId` 绑定到横幅句柄并触发早期回调。
  bool bindBannerId(MaxBannerHandle handle, AdViewId adViewId) {
    if (_disposed) return false;
    final key = _bannerKey(handle.adUnitId, handle.adFormat.value);
    if (!identical(_bannersByKey[key], handle)) return false;
    _bannersByKey.remove(key);
    _bannersById[adViewId] = handle;
    handle.adViewId = adViewId;
    handle.flushEarlyCallback(adViewId);
    return true;
  }

  /// 根据 `MaxAd` 匹配所属横幅句柄。
  MaxBannerHandle? bannerForAd(MaxAd ad) {
    final adViewId = ad.adViewId;
    return adViewId == null
        ? _bannersByKey[_bannerKey(ad.adUnitId, ad.adFormat)]
        : _bannersById[adViewId];
  }

  /// 根据加载失败信息匹配所属横幅句柄。
  MaxBannerHandle? bannerForFailure(String adUnitId, MaxError error) {
    final adViewId = error.adViewId;
    if (adViewId != null) return _bannersById[adViewId];
    return [
      ..._bannersByKey.values,
      ..._bannersById.values,
    ].where((handle) => handle.adUnitId == adUnitId).singleOrNull;
  }

  /// 分发横幅加载成功事件；若 `adViewId` 尚在绑定途中则暂存。
  void onBannerLoaded(MaxAd ad) {
    final owner = bannerForAd(ad);
    if (owner != null) {
      owner.emitLoaded(ad);
      return;
    }
    final id = ad.adViewId;
    final pending = _bannersByKey[_bannerKey(ad.adUnitId, ad.adFormat)];
    if (id != null && pending != null) {
      pending.queueEarlyCallback(id, () => pending.emitLoaded(ad));
    }
  }

  /// 分发横幅加载失败事件。
  void onBannerLoadFailed(String adUnitId, MaxError error) {
    void fail(MaxBannerHandle handle) {
      unregisterBanner(handle);
      handle.emitLoadFailed(error);
    }

    final owner = bannerForFailure(adUnitId, error);
    if (owner != null) {
      fail(owner);
      return;
    }
    final id = error.adViewId;
    if (id == null) return;
    // 原生层可能在 preload 返回 viewId 之前就抛回失败事件，按 viewId 延迟精确匹配。
    for (final pending in _bannersByKey.values) {
      if (pending.adUnitId == adUnitId) {
        pending.queueEarlyCallback(id, () => fail(pending));
      }
    }
  }

  /// 解除横幅句柄注册。
  void unregisterBanner(MaxBannerHandle handle) {
    final adViewId = handle.adViewId;
    if (adViewId != null && identical(_bannersById[adViewId], handle)) {
      _bannersById.remove(adViewId);
    }
    final key = _bannerKey(handle.adUnitId, handle.adFormat.value);
    if (identical(_bannersByKey[key], handle)) {
      _bannersByKey.remove(key);
    }
    handle.clearEarlyCallbacks();
  }

  /// 释放所有现存句柄并清空注册表。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final handle in _fullscreen.values.toSet()) {
      handle.dispose();
    }
    for (final handle in _bannersById.values.toSet()) {
      handle.dispose();
    }
    for (final handle in _bannersByKey.values.toSet()) {
      handle.dispose();
    }
    _fullscreen.clear();
    _bannersById.clear();
    _bannersByKey.clear();
  }

  String _fullscreenKey(AdType type, String adUnitId) =>
      '${type.name}:$adUnitId';

  String _bannerKey(String adUnitId, String adFormat) => '$adUnitId:$adFormat';
}
